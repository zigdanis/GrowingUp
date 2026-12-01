import Core
import Observation
import WidgetKit

@MainActor
@Observable
final class PeoplePresenter {
	private(set) var persons: [Person] = [] {
		didSet { normalizeReferenceDay() }
	}
	/// The person the full-screen viewer shows, or last showed, and whose mosaic tile it zooms from and back into; nil
	/// while a new person is added, which names the "Add" button as the place the cover grows out of and shrinks back into.
	///
	/// It outlives the viewer, so a dismissal still knows its tile, and after an add it names the new tile to scroll to.
	private(set) var selectedID: UUID?
	/// Whether the full-screen cover is over the mosaic, showing the viewer or a new person; launch always starts on the
	/// mosaic.
	var isViewing = false
	/// Whether the cover shows a new person's empty edit mode rather than the viewer's pages. It lasts until the cover has
	/// closed, so a cancelled new person shrinks back into the button as the empty page it was; a saved one becomes
	/// their own page, which shrinks into their new tile.
	private(set) var isAddingPerson = false
	/// The open editing session, a new or an existing person's, which the cover shows as its in-place edit mode. Only this
	/// session moves the navigation when its change lands; see `apply(_:from:)`.
	private(set) var editor: PersonEditorPresenter?
	/// The alert the mosaic shows; after one, the session is no moment to ask for a rating or show the widget hint.
	var error: SceneError? {
		didSet { if error != nil { configurator.noteSetback() } }
	}
	/// Whether the people are read yet; until then the mosaic offers no first person, as the library may not be empty.
	let library: PeopleLibrary
	private(set) var hasLoadedPeople = false
	@ObservationIgnored private var loadTask: Task<Void, Never>?
	/// Whether a long press put the mosaic in reordering, where tiles drag to new places instead of opening the viewer.
	private(set) var isReordering = false
	var timeTravelDock = TimeTravelDockState.closed
	/// The latest order being stored; each save waits for the one before, so the store ends in the last order shown.
	@ObservationIgnored private var orderSave: Task<Void, Error>?
	/// The `displayOrder` of each person as the store holds it, which a failed save puts the mosaic back to.
	@ObservationIgnored private var storedOrders: [UUID: Int] = [:]
	private var pendingWidgetID: UUID?
	private var pendingWidgetIndex: Int?
	/// An empty widget's link waits for the people, which decide whether it opens a new person or the "On widget" sheet.
	private var pendingAdd = false
	/// The "On widget" sheet, which chooses who the widgets show, while it is open.
	private(set) var widgetPeople: WidgetPeoplePresenter?
	/// An empty widget's link closed the cover; the "On widget" sheet opens once the cover has closed.
	private var opensWidgetPeopleAfterCover = false
	/// The in-place edit mode `add()` or `edit(_:)` opened; it lasts only while its session is still `editor`.
	private var inPlaceEditMode: PersonEditModePresenter?
	/// A removed person whose tile stays until the viewer has zoomed back into it; `coverDidClose()` then lets it leave.
	private(set) var leavingID: UUID?
	let configurator: SceneConfigurator
	private let reloadWidgets: () -> Void

	init(configurator: SceneConfigurator, reloadWidgets: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
		self.configurator = configurator
		self.reloadWidgets = Self.storedPeopleChanged(reloadWidgets: reloadWidgets, configurator: configurator)
		library = Self.makeLibrary(configurator: configurator)
	}

	/// The cover's in-place edit mode, while its session still owns editing and the cover shows.
	var editMode: PersonEditModePresenter? {
		guard let inPlaceEditMode, inPlaceEditMode.editor === editor, isViewing else { return nil }
		return inPlaceEditMode
	}

	/// Opens a new person's empty edit mode in the cover, grown out of the "Add" button; Done adds them to the end of the
	/// mosaic, Cancel drops them without a question.
	func add(from source: PersonEditorSource = .addButton) {
		guard canAdd else { return }
		finishLeaving()
		configurator.reviewPrompter?.viewerLeftForNewPerson()
		startEditing(person: nil, from: source)
		selectedID = nil
		isAddingPerson = true
		isViewing = true
	}

	/// Turns the viewer's page of `person` into its in-place edit mode.
	func edit(_ person: Person) {
		startEditing(person: person, from: .viewer)
	}

	/// Drops the draft of `session` when it is still the open one; a session that was replaced has nothing left to close.
	/// A new person has nothing to return to, so the cover closes with their draft.
	func cancelEditing(_ session: PersonEditorPresenter?) {
		guard let session, session === editor else { return }
		endEditing(.cancelled)
		if session.person == nil { isViewing = false }
	}

	/// Opens the full-screen viewer on the person with `id`, such as from their mosaic tile; tiles open nothing while
	/// reordering, and a removed person's tile that is still leaving opens nobody.
	func view(_ id: UUID, from source: PersonViewSource = .tile) {
		guard !isReordering, id != leavingID, persons.contains(where: { $0.id == id }) else { return }
		finishLeaving()
		configurator.reviewPrompter?.viewerOpened(replacingNewPerson: isAddingPerson)
		isAddingPerson = false
		selectedID = id
		isViewing = true
		configurator.analytics.track(.personViewed(source: source))
	}

	/// Follows the viewer's pager to the person with `id`, so the viewer closes into that person's tile.
	func select(_ id: UUID) {
		guard persons.contains(where: { $0.id == id }) else { return }
		// The pager also reports the page it already shows, as when it first appears.
		if id != selectedID, isViewing, !isAddingPerson { configurator.analytics.track(.personViewed(source: .swipe)) }
		selectedID = id
	}

	/// Finishes what waited for the cover to close: a removed person's tile leaves the mosaic, and a new person's page is
	/// gone. A cover opened again meanwhile keeps what it shows.
	func coverDidClose() {
		guard !isViewing else { return }
		isAddingPerson = false
		finishLeaving()
		// A viewer that showed someone may start a rating request; see `takeReviewRequest(_:)`.
		configurator.reviewPrompter?.viewerClosed(people: persons)
		if opensWidgetPeopleAfterCover {
			opensWidgetPeopleAfterCover = false
			openWidgetPeople(from: .widget)
		}
	}

	/// Lets the mosaic's tiles be dragged to new places, as a long press on one does; a removed person's tile that is
	/// still leaving is no longer among them.
	func startReordering() {
		guard persons.contains(where: { $0.id != leavingID }) else { return }
		isReordering = true
		collapseTimeTravel()
	}

	/// Returns the mosaic to opening people from their tiles.
	func finishReordering() { isReordering = false }

	/// Moves the person with `id` to `index` of the mosaic while reordering, such as under a dragged tile; `saveOrder()`
	/// then stores the new order. A removed person's tile that is still leaving stays where it is.
	func move(_ id: UUID, to index: Int) {
		guard isReordering, id != leavingID else { return }
		place(id, at: index)
	}

	/// Moves the person with `id` `offset` places along the mosaic, as VoiceOver's "Move earlier" and "Move later" do on
	/// a tile; unlike a drag it needs no reordering. `saveOrder()` then stores the new order. A removed person's tile that
	/// is still leaving stays where it is, and the others move past it.
	func shift(_ id: UUID, by offset: Int) {
		let staying = persons.filter { $0.id != leavingID }
		guard let index = staying.firstIndex(where: { $0.id == id }) else { return }
		let neighbour = staying[min(max(index + offset, 0), staying.count - 1)].id
		guard let destination = persons.firstIndex(where: { $0.id == neighbour }) else { return }
		place(id, at: destination)
	}

	private func place(_ id: UUID, at index: Int) {
		guard let source = persons.firstIndex(where: { $0.id == id }) else { return }
		let destination = min(max(index, 0), persons.count - 1)
		guard source != destination else { return }
		var reordered = persons
		reordered.insert(reordered.remove(at: source), at: destination)
		persons = reordered
	}

	/// Stores the mosaic's current order, as a dragged tile lands; when the latest save fails, the people return to the order
	/// that is stored. A failed save that a newer one superseded changes nothing: the newer save stores the whole order.
	///
	/// A removed person's tile that is still leaving has no place left to store.
	func saveOrder() async {
		let staying = persons.filter { $0.id != leavingID }
		let order = staying.map(\.id)
		guard order != staying.sorted().map(\.id) else { return }
		// The people take their new places at once, so a change saved meanwhile keeps them where they are shown.
		for (place, index) in persons.indices.filter({ persons[$0].id != leavingID }).enumerated() {
			persons[index].displayOrder = place + 1
		}
		let previous = orderSave
		let save = Task { [weak self, reorderUseCase = configurator.reorderUseCase] in
			_ = await previous?.result
			try await reorderUseCase.reorder(order)
			// Noted as part of the save, so a newer save that fails finds every order stored before it.
			for (index, id) in order.enumerated() { self?.storedOrders[id] = index + 1 }
		}
		orderSave = save
		do {
			try await save.value
			reloadWidgets()
			configurator.analytics.track(.peopleReordered(peopleCount: staying.count))
		} catch {
			guard orderSave == save else { return }
			// Saves are all or nothing and run in turn, so the store holds the order of the last one that succeeded.
			for index in persons.indices {
				persons[index].displayOrder = storedOrders[persons[index].id] ?? persons[index].displayOrder
			}
			persons.sort()
			self.error = SceneError(error)
			configurator.analytics.report(AnalyticsFailure(operation: "save_order", error: error))
		}
	}

	func open(_ url: URL) {
		if URLComponents(url: url, resolvingAgainstBaseURL: false)?.host == Constants.widgetAddPersonHost {
			pendingAdd = true
			if library.state == .loaded { followAddPersonLink() }
			return
		}
		guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
		if let item = components.queryItems?.first(where: { $0.name == Constants.widgetPersonIDKey }) {
			guard let value = item.value, let id = UUID(uuidString: value) else { return }
			pendingWidgetID = id
			pendingWidgetIndex = nil
		} else {
			guard let value = components.queryItems?.first(where: { $0.name == Constants.widgetPersonIndexKey })?.value,
				let index = Int(value), index >= 0
			else { return }
			pendingWidgetIndex = index
			pendingWidgetID = nil
		}
		configurator.analytics.track(.widgetLinkOpened(target: .person))
		if library.state == .loaded { selectWidgetPerson() }
	}

	private func selectWidgetPerson() {
		let id = pendingWidgetID
		let index = pendingWidgetIndex
		pendingWidgetID = nil
		pendingWidgetIndex = nil
		let target: UUID?
		if let id {
			target = persons.contains(where: { $0.id == id }) ? id : nil
		} else if let index {
			let pinned = persons.filter(\.isOnWidget).sorted()
			target = pinned.indices.contains(index) ? pinned[index].id : nil
		} else {
			target = nil
		}
		guard let target else { return }
		// The person opens over the mosaic, so closing the viewer lands on the mosaic like a tile tap would.
		closeWidgetPeople()
		opensWidgetPeopleAfterCover = false
		endEditing(.replaced)
		isReordering = false
		view(target, from: .widget)
	}

	/// Opens an editing session for `person`, or a new person, as the cover's in-place edit mode.
	private func startEditing(person: Person?, from source: PersonEditorSource) {
		endEditing(.replaced)
		// The "Add person" link of a widget may arrive while reordering, which editing ends.
		isReordering = false
		weak var session: PersonEditorPresenter?
		let editor = configurator.editor(person: person, onMutation: { [weak self] in self?.apply($0, from: session) })
		session = editor
		self.editor = editor
		inPlaceEditMode = PersonEditModePresenter(
			editor: editor, now: configurator.now, referenceDay: referenceClock.day, calendar: referenceClock.calendar,
			onCancel: { [weak self, weak editor] in self?.cancelEditing(editor) })
		configurator.analytics.track(.personEditorOpened(isNewPerson: person == nil, source: source))
	}

	/// Ends the open session, if any, as `outcome` without moving the navigation.
	private func endEditing(_ outcome: PersonEditorOutcome) {
		guard let editor else { return }
		self.editor = nil
		inPlaceEditMode?.abandonImport()
		inPlaceEditMode = nil
		configurator.analytics.track(.personEditorClosed(isNewPerson: editor.person == nil, outcome: outcome))
	}

	/// Lets the removed person whose tile waited for the viewer leave the mosaic.
	private func finishLeaving() {
		guard let leavingID else { return }
		self.leavingID = nil
		persons.removeAll { $0.id == leavingID }
		if selectedID == leavingID { selectedID = nil }
	}

	/// Applies a change that `session`, the editor that made it, has persisted.
	///
	/// The people always take the change, but only the editor still on screen moves the navigation and closes: a widget
	/// link or a newer editor that replaced it while it was saving keeps what it shows. A saved edit returns the viewer to
	/// showing the updated person; a saved new person becomes their own page, which shrinks into their new tile.
	func apply(_ mutation: PersonMutation, from session: PersonEditorPresenter?) {
		let ownsNavigation = session != nil && session === editor
		let previous = persons.first { $0.id == mutation.person.id }
		switch mutation {
		case .saved(let person):
			storedOrders[person.id] = person.displayOrder
			if let index = persons.firstIndex(where: { $0.id == person.id }) {
				persons[index] = person
			} else {
				persons.append(person)
				// A new person lands on the mosaic, which scrolls to their new tile.
				if ownsNavigation {
					isViewing = false
					isAddingPerson = false
				}
			}
			persons.sort()
			if ownsNavigation { selectedID = person.id }
		case .removed(let person):
			configurator.noteSetback()
			storedOrders[person.id] = nil
			// Back on the mosaic, where the missing tile shows what was removed; a neighbour's page would hide it. A viewer
			// a widget link opened on the removed person closes too, as nothing is left to show.
			if isViewing, ownsNavigation || selectedID == person.id {
				// The viewer zooms back into the person's tile first, which then leaves; see `coverDidClose()`.
				finishLeaving()
				leavingID = person.id
				selectedID = person.id
				isViewing = false
			} else {
				persons.removeAll { $0.id == person.id }
				if ownsNavigation || selectedID == person.id { selectedID = nil }
			}
		}
		// Everyone the store holds now: a removed person whose tile is still leaving is gone already.
		let stored = persons.filter { $0.id != leavingID }
		// The counts change first, so the events of this change carry the new ones.
		configurator.analytics.update(AnalyticsContext(people: stored))
		configurator.analytics.track(mutation.analyticsEvent(previous: previous, people: stored))
		if ownsNavigation { endEditing(mutation.editorOutcome) }
		reloadWidgets()
	}
}

extension PeoplePresenter {
	/// Reads the people until a read succeeds, such as at launch, from Retry or on return to the app; once they are
	/// loaded, the presenter keeps them itself and a later call changes nothing, whatever is open.
	func load() async {
		if let loadTask {
			await loadTask.value
			return
		}
		let task = Task { await performLoad() }
		loadTask = task
		await task.value
		if loadTask == task { loadTask = nil }
	}

	private func performLoad() async {
		guard let result = await library.read() else { return }
		switch result {
		case .success(let loaded):
			hasLoadedPeople = true
			persons = loaded.sorted()
			storedOrders = Dictionary(persons.map { ($0.id, $0.displayOrder) }, uniquingKeysWith: { first, _ in first })
			configurator.analytics.update(AnalyticsContext(people: persons))
			selectWidgetPerson()
			if pendingAdd { followAddPersonLink() }
		case .failure:
			// The mosaic shows the people as unavailable, with Retry, instead of an alert over an empty library.
			configurator.noteSetback()
			// A link that came before a failed read must not open the editor or a person after a later successful one.
			pendingAdd = false
			pendingWidgetIndex = nil
			pendingWidgetID = nil
		}
	}

	/// Reads the people again after a restore added some to the store. A restore only adds, so whoever is shown stays.
	func reloadAfterRestore() async {
		defer { reloadWidgets() }
		guard library.state == .loaded, let stored = try? await configurator.fetchUseCase.fetchPersons() else { return }
		let shown = Set(persons.map(\.id))
		let added = stored.filter { !shown.contains($0.id) }
		guard !added.isEmpty else { return }
		hasLoadedPeople = true
		persons = (persons + added).sorted()
		for person in added { storedOrders[person.id] = person.displayOrder }
		configurator.analytics.update(AnalyticsContext(people: storedPersons))
	}
}

extension PeoplePresenter {
	/// Opens what an empty widget's link asks for: a new person in an empty library, else the "On widget" sheet, as the
	/// widget is empty because nobody was chosen and a new person would duplicate someone.
	fileprivate func followAddPersonLink() {
		pendingAdd = false
		guard !storedPersons.isEmpty else {
			configurator.analytics.track(.widgetLinkOpened(target: .addPerson))
			add(from: .widget)
			return
		}
		configurator.analytics.track(.widgetLinkOpened(target: .choosePeople))
		// The sheet opens over the mosaic, so the cover closes first, with any draft in it.
		endEditing(.replaced)
		isReordering = false
		if isViewing {
			isViewing = false
			opensWidgetPeopleAfterCover = true
		} else {
			openWidgetPeople(from: .widget)
		}
	}

	/// Opens the "On widget" sheet over the mosaic; one already open stays as it is.
	func openWidgetPeople(from source: WidgetPeopleSource) {
		guard widgetPeople == nil, library.state == .loaded else { return }
		widgetPeople = WidgetPeoplePresenter(
			source: source, configurator: configurator, people: { [weak self] in self?.storedPersons ?? [] },
			onSaved: { [weak self] in self?.applyWidgetMembership(of: $0) })
	}

	func closeWidgetPeople() {
		widgetPeople?.close()
		widgetPeople = nil
	}

	/// Takes the widget membership the store saved for `person` from the "On widget" sheet; the rest of them stays as
	/// shown, such as a place a reordering is still saving.
	fileprivate func applyWidgetMembership(of person: Person) {
		guard let index = persons.firstIndex(where: { $0.id == person.id }) else { return }
		persons[index].isOnWidget = person.isOnWidget
		configurator.analytics.update(AnalyticsContext(people: storedPersons))
		reloadWidgets()
	}
}

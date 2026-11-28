import Core
import Observation
import SwiftUI

/// The in-place edit mode of an existing person's page or of a new, still empty person: what the screen shows and does
/// while it edits, on top of the `PersonEditorPresenter` session that holds the draft and saves or removes it.
///
/// The mode only ends through Cancel, which drops the draft at once without asking, or Done, which saves it. Leaving the
/// app keeps the draft as it is. `PeoplePresenter` owns the session, so a widget link or a newer session that replaces
/// it ends the mode as well.
@MainActor
@Observable
final class PersonEditModePresenter {
	let editor: PersonEditorPresenter
	/// The centred card over the screen, if any; there is only ever one.
	private(set) var popover: PersonEditPopover?
	/// Whether the removal alert is up.
	var isConfirmingRemoval = false
	/// A brief note after a photo was added: the capture date it brought, or that it brought none.
	private(set) var statusMessage: String?
	/// The photo being framed: the person's original, or a main picture saved before originals were kept; `nil` without a
	/// main picture or until it loads. Right after another photo is selected it still holds the previous one's pixels
	/// until the new one loads, so nothing flashes; `isLoadedPhotoCurrent` tells whether it is the selected photo's.
	private(set) var photo: UIImage?
	/// The widget picture shown as it is while no main photo shows, as the person's page shows it: only a main photo
	/// is framed. `nil` while there is a main photo, without a widget picture, or until it loads.
	private(set) var backdrop: UIImage?
	/// Whether no picture of the draft loads, so it shows the person's monogram, as their page does. A new person's draft
	/// has none, as it gets its own monogram colour only once added.
	private(set) var showsMonogram: Bool
	/// Where the photo sits now, rubber-banding while a pinch or drag moves it.
	private(set) var framing = PhotoFraming.identity
	/// Whether a pinch or drag is moving the photo.
	private(set) var isFraming = false
	/// Whether Done is rendering the framing and saving.
	private(set) var isFinishing = false
	/// Whether the framing of one photo is being rendered before another is framed, added or saved, or the circle's
	/// photo is being prepared; thumbnails, the circle and Done wait for it, so no two of them interleave.
	var isTransitioningPhoto: Bool { activeTransitions > 0 }
	/// The transitions under way; overlapping ones, such as a photo added while the circle's photo loads, each hold the
	/// others until the last one ends.
	private var activeTransitions = 0
	/// Where the photo rests between gestures; a gesture moves it from here.
	private var restingFraming = PhotoFraming.identity
	/// Where the photo shows what the saved main picture shows, as the viewer did: Done saves nothing new from here.
	private(set) var savedFraming = PhotoFraming.identity
	/// The photos given a new framing that no save has stored yet, whichever photo is framed now; a framing counts once
	/// a save lands with its photo still on the timeline, a retry's included.
	private var unsavedReframes: Set<UUID> = []
	/// The framing being rendered into its photo's picture, which another commit waits for rather than rendering twice.
	private var reframeCommit: Task<Void, Never>?
	/// The identity of the framing source `photo` holds, which `framing` belongs to; a reload of the same photo keeps it.
	private var framedPhotoID: UUID?
	/// The timeline photo `photo` was loaded for.
	private var loadedTimelinePhotoID: UUID?
	/// The whole window, safe areas included: the canvas the photo fills, as on the viewer's page.
	private var canvas = CGSize.zero
	private var safeAreaInsets = EdgeInsets()
	private let now: () -> Date
	let calendar: Calendar
	let locale: Locale
	/// The device, whose iPad windows keep dimmed bars beside the crop frame; see `CropGeometry.padSideBar`.
	private let idiom: UIUserInterfaceIdiom
	private let onCancel: () -> Void

	init(
		editor: PersonEditorPresenter, now: @escaping () -> Date, referenceDay: CalendarDay? = nil, calendar: Calendar = .autoupdatingCurrent,
		locale: Locale = .autoupdatingCurrent, idiom: UIUserInterfaceIdiom = UIDevice.current.userInterfaceIdiom,
		onCancel: @escaping () -> Void
	) {
		self.editor = editor
		// A person without any picture shows the monogram at once; a picture that is loading never flashes it first.
		showsMonogram = editor.person != nil && editor.appImage == nil && editor.widgetImage == nil
		self.now = now
		self.calendar = calendar
		self.locale = locale
		self.idiom = idiom
		self.onCancel = onCancel
		// The edit mode frames the photo the viewer showed on its day, else the primary one.
		if let referenceDay, let person = editor.person,
			let viewed = person.photo(for: referenceDay, today: CalendarDay(date: now(), calendar: calendar), calendar: calendar)
		{
			editor.selectPhoto(viewed.id)
		}
	}

	// MARK: - Fields

	/// The day of birth on its capsule, such as "Apr 19, 2026" or "19 апр. 2026 г.".
	var dateText: String {
		editor.birthday.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar))
	}

	/// The time of birth on its capsule, always shown; midnight, such as "00:00", stands for an unknown time.
	var timeText: String {
		editor.birthday.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar))
	}

	/// The age the edited birthday gives right now, such as "5 years, 3 months": it confirms the date was entered right.
	var ageText: String {
		AgeSummary(birthday: editor.birthday, now: now(), finestUnit: .minutes, calendar: calendar).localizedCompact(locale: locale)
	}

	/// The removal alert's title with the person's saved name.
	var removalTitle: String {
		String(localized: "Remove \(editor.person?.name ?? editor.name)?", locale: locale)
	}

	/// Whether the draft is a new person, who is only added by Done.
	var isNewPerson: Bool { editor.person == nil }

	/// The widget picture's button only makes sense with a primary photo to frame it from.
	var showsWidgetPictureButton: Bool { editor.primaryPhoto != nil }

	/// A new person has nobody to remove yet.
	var showsRemoveButton: Bool { !isNewPerson }

	/// Whether `photo` holds the selected photo's framing source, so gestures, the crop frame and a new framing belong to
	/// it; false while another photo selected meanwhile is still loading.
	var isLoadedPhotoCurrent: Bool {
		photo != nil && loadedTimelinePhotoID == editor.selectedPhotoID && framedPhotoID == editor.framingSource?.id
	}

	/// Whether the photo was moved or zoomed away from how the viewer showed it.
	var hasReframed: Bool { isLoadedPhotoCurrent && framing != savedFraming }

	/// Done saves a changed draft with a name, a new framing counting as a change.
	var canSave: Bool {
		!isFinishing && !isTransitioningPhoto && (editor.canSave || (hasReframed && editor.isReadyToSave))
	}

	/// Cancel waits while a save is in flight.
	var canCancel: Bool { !isFinishing && !editor.isBusy }

	// MARK: - Actions

	func show(_ popover: PersonEditPopover) {
		isConfirmingRemoval = false
		self.popover = popover
		if popover == .date || popover == .time { editor.analytics.track(.birthdayPickerOpened(popover)) }
	}

	func dismissPopover() { popover = nil }

	func confirmRemoval() {
		popover = nil
		isConfirmingRemoval = true
	}

	/// Drops every edit at once; the draft is not worth a question.
	func cancel() {
		guard canCancel else { return }
		onCancel()
	}

	/// Renders a new framing of the photo into the main picture and saves the draft through the editor, which then closes
	/// the mode; true when the save landed. The photo itself stays whole, so the next framing can reach back to all of it.
	@discardableResult
	func done() async -> Bool {
		guard canSave else { return false }
		isFinishing = true
		defer { isFinishing = false }
		await commitPendingReframe()
		guard await editor.save() else { return false }
		let stored = Set(editor.photos.map(\.id))
		if !unsavedReframes.isDisjoint(with: stored) { editor.analytics.track(.photoReframed) }
		unsavedReframes = []
		return true
	}

	/// Removes the person; true when the removal landed.
	@discardableResult
	func remove() async -> Bool {
		isConfirmingRemoval = false
		return await editor.remove()
	}

	/// Keeps the framing of the photo shown now before the photo flow opens to add another.
	func prepareToAddPhoto() async {
		await transition {}
	}

	/// Adds a newly picked photo from `source`, framed in the photo flow, to the timeline, and notes the capture date it
	/// brought, or that it brought none; a photo just taken with the camera is dated today and needs no note.
	func placePhoto(_ framed: FramedPhoto, from source: ImageCaptureSource) async {
		await transition { [self] in
			guard editor.canAddPhoto else { return }
			editor.addPhoto(framed, from: source)
			guard let added = editor.selectedPhoto else { return }
			if let taken = added.exifDay {
				statusMessage = String(localized: "Date from photo: \(TimeTravelFormat.date(taken, locale: locale, calendar: calendar))", locale: locale)
			} else {
				statusMessage = added.isDated ? nil : String(localized: "No capture date — tap to set", locale: locale)
			}
		}
	}

	/// The note after an added photo has been read.
	func clearStatusMessage() { statusMessage = nil }

	/// Frames the photo with `id`, rendering a moved or zoomed photo into its picture first so its new framing is kept.
	/// A tap while another photo is still being switched to is dropped.
	func selectPhoto(_ id: UUID) async {
		guard !isTransitioningPhoto, id != editor.selectedPhotoID else { return }
		await transition { [self] in
			editor.selectPhoto(id)
			statusMessage = nil
		}
	}

	/// Removes the photo being framed, from the photo menu, and the note about it.
	func removeSelectedPhoto() {
		clearStatusMessage()
		editor.removeMainPhoto()
	}

	/// The photo the widget's circle is framed from: always the primary photo, whichever one is selected, and never
	/// pixels still showing from a photo selected before; nil while another photo is being switched to or Done saves.
	func widgetFramingSource() async -> UIImage? {
		guard !isTransitioningPhoto, !isFinishing else { return nil }
		activeTransitions += 1
		defer { activeTransitions -= 1 }
		await commitPendingReframe()
		if editor.selectedPhotoID == editor.primaryPhotoID, isLoadedPhotoCurrent { return photo }
		return await editor.loadPrimaryFramingSource()
	}

	/// Runs `change` once the framing of the photo shown now is kept, with thumbnails, the circle and Done held meanwhile.
	private func transition(_ change: () -> Void) async {
		activeTransitions += 1
		defer { activeTransitions -= 1 }
		await commitPendingReframe()
		change()
	}

	/// Renders a moved or zoomed photo into the picture of the photo it shows, which stays that photo's even when another
	/// is selected or the photo removed meanwhile; a commit already rendering is waited for rather than repeated.
	private func commitPendingReframe() async {
		if let reframeCommit {
			await reframeCommit.value
			return
		}
		guard hasReframed, let photo, let geometry = geometry(of: photo), let targetID = editor.selectedPhotoID,
			targetID == loadedTimelinePhotoID, framedPhotoID == editor.framingSource?.id
		else { return }
		let committed = framing
		let task = Task { [self] in
			let framed = await geometry.output(of: photo, scale: committed.scale, offset: committed.offset)
			guard editor.reframePhoto(id: targetID, framed: framed) else { return }
			unsavedReframes.insert(targetID)
			guard editor.selectedPhotoID == targetID else { return }
			// The main picture now shows this framing; a gesture since keeps moving from where it rests.
			savedFraming = committed
			if !isFraming, framing == committed { restingFraming = committed }
			framedPhotoID = editor.framingSource?.id
		}
		reframeCommit = task
		await task.value
		reframeCommit = nil
	}

	/// Places a separately framed circle as the widget picture, framed from the primary photo with `primaryPhotoID`;
	/// one framed from a photo that is no longer primary is dropped.
	func placeWidgetPicture(_ framed: FramedPhoto, primaryPhotoID: UUID? = nil) {
		if let primaryPhotoID, primaryPhotoID != editor.primaryPhotoID { return }
		editor.setWidgetPhoto(framed)
		editor.analytics.track(.widgetPictureFramed)
	}

	// MARK: - Framing

	/// Loads the photo the draft's main picture is framed from, else its widget picture as the backdrop, else settles on
	/// the monogram: the person's page picks the same way. The photo opens on the region its main picture shows, as the
	/// viewer showed it; the same photo loaded again, as when the screen returns from the widget picture's crop, keeps
	/// its framing.
	func loadPhoto() async {
		let targetTimelineID = editor.selectedPhotoID
		let targetSourceID = editor.framingSource?.id
		// The same photo stays loaded, and framed as it was, when only a picture framed from it changed.
		if targetSourceID != nil, isLoadedPhotoCurrent { return }
		let loaded = await editor.loadFramingSource()
		// Another photo selected or framed meanwhile loads in its own turn; these pixels are not its.
		guard !Task.isCancelled, editor.selectedPhotoID == targetTimelineID, editor.framingSource?.id == targetSourceID else { return }
		let isAnotherPhoto = loaded == nil || targetSourceID != framedPhotoID || targetTimelineID != loadedTimelinePhotoID
		photo = loaded
		loadedTimelinePhotoID = loaded == nil ? nil : targetTimelineID
		framedPhotoID = loaded == nil ? nil : targetSourceID
		if isAnotherPhoto {
			savedFraming = loaded.flatMap(geometry(of:)).map(framingOfSavedPicture(in:)) ?? .identity
			restAtSavedFraming()
		}
		guard loaded == nil else {
			backdrop = nil
			showsMonogram = false
			return
		}
		let widgetPicture = await editor.loadWidgetPicture()
		guard !Task.isCancelled else { return }
		backdrop = widgetPicture
		showsMonogram = widgetPicture == nil && !isNewPerson
	}

	/// Takes the window's size and safe area. A photo at rest where the saved picture shows it stays there on the new
	/// canvas; one moved since keeps covering the crop frame.
	func updateCanvas(_ size: CGSize, safeAreaInsets: EdgeInsets) {
		let wasReframed = restingFraming != savedFraming
		canvas = size
		self.safeAreaInsets = safeAreaInsets
		// A photo selected meanwhile places itself once it has loaded.
		guard isLoadedPhotoCurrent, let geometry = photo.flatMap(geometry(of:)) else { return }
		savedFraming = framingOfSavedPicture(in: geometry)
		guard wasReframed else {
			restAtSavedFraming()
			return
		}
		let scale = geometry.clampScale(restingFraming.scale)
		restingFraming = PhotoFraming(scale: scale, offset: geometry.clampOffset(restingFraming.offset, scale: scale))
		framing = restingFraming
	}

	/// Where the photo shows the region of it the saved main picture shows.
	private func framingOfSavedPicture(in geometry: CropGeometry) -> PhotoFraming {
		// Without a stored source-relative crop, a legacy picture keeps the viewer's aspect-fill placement.
		guard editor.originalImage != nil, let crop = editor.mainCrop else {
			let scale = geometry.clampScale(1)
			return PhotoFraming(scale: scale, offset: geometry.clampOffset(.zero, scale: scale))
		}
		return geometry.framing(showing: crop)
	}

	/// The crop math shared with `CropStep`: only the crop frame must stay covered, so a saved framing that fits the
	/// portrait column in a wide window reopens without being forced to zoom in to cover the whole window.
	func geometry(of photo: UIImage) -> CropGeometry? {
		guard canvas.width > 0, canvas.height > 0 else { return nil }
		return CropGeometry(image: photo, shape: .rectangle, container: canvas, insets: safeAreaInsets, idiom: idiom)
	}
}

// MARK: - Gestures

extension PersonEditModePresenter {
	/// The geometry of the photo the gestures may move: the selected one, once it has loaded.
	private var currentGeometry: CropGeometry? {
		guard isLoadedPhotoCurrent else { return nil }
		return photo.flatMap(geometry(of:))
	}

	func drag(by translation: CGSize) {
		guard let geometry = currentGeometry else { return }
		isFraming = true
		let proposed = CGSize(
			width: restingFraming.offset.width + translation.width, height: restingFraming.offset.height + translation.height)
		framing.offset = geometry.rubberBandOffset(proposed, scale: framing.scale)
	}

	/// Ends a drag; one whose photo changed meanwhile, as when another photo was selected, only ends the gesture.
	func endDrag() {
		guard let geometry = currentGeometry else {
			isFraming = false
			return
		}
		framing.offset = geometry.clampOffset(framing.offset, scale: framing.scale)
		restingFraming.offset = framing.offset
		isFraming = false
	}

	func magnify(by magnification: CGFloat) {
		guard let geometry = currentGeometry else { return }
		isFraming = true
		framing.scale = geometry.rubberBandedScale(restingFraming.scale * magnification)
		framing.offset = geometry.rubberBandOffset(framing.offset, scale: framing.scale)
	}

	/// Ends a pinch; one whose photo changed meanwhile, as when another photo was selected, only ends the gesture.
	func endMagnify() {
		guard let geometry = currentGeometry else {
			isFraming = false
			return
		}
		let scale = geometry.clampScale(framing.scale)
		framing = PhotoFraming(scale: scale, offset: geometry.clampOffset(framing.offset, scale: scale))
		restingFraming = framing
		isFraming = false
	}

	/// Puts the photo back as the viewer showed it, as a double tap does; nothing while the selected photo loads.
	func resetFraming() {
		guard isLoadedPhotoCurrent else { return }
		restAtSavedFraming()
	}

	/// Places the photo where the saved main picture shows it, with no gesture under way.
	private func restAtSavedFraming() {
		framing = savedFraming
		restingFraming = savedFraming
		isFraming = false
	}
}

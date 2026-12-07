import Core
import Observation

/// The "On widget" sheet: everyone in mosaic order with a switch each, which puts them on the widgets or takes them off
/// at once.
@MainActor
@Observable
final class WidgetPeoplePresenter {
	let source: WidgetPeopleSource
	/// The sheet's own alert: the mosaic's cannot show over the sheet.
	var error: SceneError? {
		didSet { if error != nil { configurator.noteSetback() } }
	}
	private(set) var savingValues: [UUID: Bool] = [:]
	/// Set when the sheet first shows: a sheet held back behind another presentation and closed unseen tracks nothing.
	@ObservationIgnored private var pinnedBefore: Int?
	@ObservationIgnored private let people: () -> [Person]
	@ObservationIgnored private let configurator: SceneConfigurator
	@ObservationIgnored private let onSaved: (Person) -> Void

	init(source: WidgetPeopleSource, configurator: SceneConfigurator, people: @escaping () -> [Person], onSaved: @escaping (Person) -> Void) {
		self.source = source
		self.configurator = configurator
		self.people = people
		self.onSaved = onSaved
	}

	func appear() {
		guard pinnedBefore == nil else { return }
		let everyone = persons
		let pinned = everyone.filter(\.isOnWidget).count
		pinnedBefore = pinned
		configurator.analytics.track(.widgetPeopleOpened(source: source, peopleCount: everyone.count, pinnedCount: pinned))
	}

	var persons: [Person] { people() }

	var pinnedCount: Int { persons.filter { savingValues[$0.id] ?? $0.isOnWidget }.count }

	/// A person still being taken off keeps their place until the store has it, so a seventh is never sent early.
	var isFull: Bool {
		persons.filter { $0.isOnWidget || savingValues[$0.id] == true }.count >= Constants.widgetPeopleLimit
	}

	var isSaving: Bool { !savingValues.isEmpty }

	func isSaving(_ person: Person) -> Bool { savingValues[person.id] != nil }

	func isOnWidget(_ person: Person) -> Bool {
		savingValues[person.id] ?? persons.first { $0.id == person.id }?.isOnWidget ?? person.isOnWidget
	}

	func isLockedOut(_ person: Person) -> Bool {
		!isOnWidget(person) && isFull
	}

	func setOnWidget(_ isOn: Bool, for person: Person) async {
		guard savingValues[person.id] == nil, isOnWidget(person) != isOn, !(isOn && isFull) else { return }
		savingValues[person.id] = isOn
		defer { savingValues[person.id] = nil }
		do {
			onSaved(try await configurator.pinUseCase.setOnWidget(isOn, personID: person.id))
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			if error as? CoreError != .widgetPeopleLimitReached {
				configurator.analytics.report(AnalyticsFailure(operation: "pin_person", error: error))
			}
		}
	}

	func close() {
		guard let pinnedBefore else { return }
		let pinnedAfter = persons.filter(\.isOnWidget).count
		configurator.analytics.track(.widgetPeopleClosed(source: source, pinnedBefore: pinnedBefore, pinnedAfter: pinnedAfter))
	}
}

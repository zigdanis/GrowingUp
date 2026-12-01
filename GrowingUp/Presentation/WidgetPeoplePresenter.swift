import Core
import Observation

/// The "On widget" sheet: everyone in mosaic order with a switch each, which puts them on the widgets or takes them off
/// at once. The widgets hold six people, so with six on the other switches are disabled.
///
/// The people are the mosaic's, which take a switch's change only once the store has it; until then the switch shows
/// the value it was turned to. A failed save shows an alert and the switch returns to the stored value.
@MainActor
@Observable
final class WidgetPeoplePresenter {
	let source: WidgetPeopleSource
	/// The sheet's own alert: the mosaic's cannot show over the sheet.
	var error: SceneError? {
		didSet { if error != nil { configurator.noteSetback() } }
	}
	/// The switches whose save is still running, at the value they were turned to.
	private(set) var pending: [UUID: Bool] = [:]
	@ObservationIgnored private let pinnedBefore: Int
	@ObservationIgnored private let people: () -> [Person]
	@ObservationIgnored private let configurator: SceneConfigurator
	@ObservationIgnored private let onSaved: (Person) -> Void

	/// - Parameters:
	///   - people: The mosaic's people, in its order.
	///   - onSaved: Takes a person the store saved with their new widget membership.
	init(source: WidgetPeopleSource, configurator: SceneConfigurator, people: @escaping () -> [Person], onSaved: @escaping (Person) -> Void) {
		self.source = source
		self.configurator = configurator
		self.people = people
		self.onSaved = onSaved
		let everyone = people()
		pinnedBefore = everyone.filter(\.isOnWidget).count
		configurator.analytics.track(.widgetPeopleOpened(source: source, peopleCount: everyone.count, pinnedCount: pinnedBefore))
	}

	var persons: [Person] { people() }

	var pinnedCount: Int { persons.filter { pending[$0.id] ?? $0.isOnWidget }.count }

	/// Whether the widgets hold as many people as they fit.
	var isFull: Bool { pinnedCount >= Constants.widgetPeopleLimit }

	/// What `person`'s switch shows, from the stored people rather than the copy passed in, which may be older.
	func isOnWidget(_ person: Person) -> Bool {
		pending[person.id] ?? persons.first { $0.id == person.id }?.isOnWidget ?? person.isOnWidget
	}

	/// Whether `person`'s switch is off with no room left to turn it on.
	func isLockedOut(_ person: Person) -> Bool {
		!isOnWidget(person) && isFull
	}

	/// Stores whether `person` is on the widgets; a switch still saving takes no new value.
	func setOnWidget(_ isOn: Bool, for person: Person) async {
		guard pending[person.id] == nil, isOnWidget(person) != isOn, !(isOn && isFull) else { return }
		pending[person.id] = isOn
		defer { pending[person.id] = nil }
		do {
			onSaved(try await configurator.pinUseCase.setOnWidget(isOn, personID: person.id))
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			// Another session that filled the last place meanwhile is a rule the alert explains, not a failure.
			if error as? CoreError != .widgetPeopleLimitReached {
				configurator.analytics.report(AnalyticsFailure(operation: "pin_person", error: error))
			}
		}
	}

	/// The sheet closed; the people on the widgets are counted as stored, without a switch still saving.
	func close() {
		let pinnedAfter = persons.filter(\.isOnWidget).count
		configurator.analytics.track(.widgetPeopleClosed(source: source, pinnedBefore: pinnedBefore, pinnedAfter: pinnedAfter))
	}
}

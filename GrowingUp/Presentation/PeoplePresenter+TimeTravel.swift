import Core
import Foundation

extension PeoplePresenter {
	var referenceClock: ReferenceClock { configurator.referenceClock }

	/// The days the ruler covers: from the eldest stored person's day of birth to three years past today; nil without
	/// anyone, as no clock button shows then.
	var referenceRange: ClosedRange<CalendarDay>? {
		ReferenceClock.range(for: storedPersons, today: referenceClock.today, calendar: referenceClock.calendar)
	}

	/// Moves the whole app to `day`, kept within the range; today returns to the present.
	func setReferenceDay(_ day: CalendarDay?) {
		referenceClock.set(day, range: referenceRange)
		if !referenceClock.isShifted, timeTravelDock == .compact { timeTravelDock = .closed }
	}

	/// Returns to the present, and the ruler goes away with the shifted day.
	func returnToToday() {
		referenceClock.resetToToday()
		timeTravelDock = .closed
	}

	/// Raises the dock from the clock button or the capsule.
	func openTimeTravel() {
		guard !storedPersons.isEmpty else { return }
		timeTravelDock = .open
	}

	/// Folds the dock: away in the present, into the amber capsule on another day.
	func collapseTimeTravel() {
		guard timeTravelDock == .open else { return }
		timeTravelDock = referenceClock.isShifted ? .compact : .closed
	}

	/// Starts reordering the mosaic, as a long press on a tile does; "Done" takes the time ruler's place, which folds to
	/// wait for it.
	func startReorderingUnderTimeTravel() {
		startReordering()
		if isReordering { collapseTimeTravel() }
	}

	/// Keeps the saved day valid for the people now stored, as at launch, on return to the app and after every change;
	/// the dock follows a day that returned to the present.
	func normalizeReferenceDay() {
		referenceClock.normalize(range: referenceRange)
		if storedPersons.isEmpty {
			timeTravelDock = .closed
		} else if !referenceClock.isShifted, timeTravelDock == .compact {
			timeTravelDock = .closed
		} else if referenceClock.isShifted, timeTravelDock == .closed {
			timeTravelDock = .compact
		}
	}

	/// The people the store holds: a removed person whose tile is still leaving is gone already.
	private var storedPersons: [Person] {
		persons.filter { $0.id != leavingID }
	}
}

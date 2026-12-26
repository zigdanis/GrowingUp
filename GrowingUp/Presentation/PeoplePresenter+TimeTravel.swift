import Core
import Foundation

extension PeoplePresenter {
	var referenceClock: ReferenceClock { configurator.referenceClock }

	var referenceRange: ClosedRange<CalendarDay>? {
		ReferenceClock.range(for: storedPersons, today: referenceClock.today, calendar: referenceClock.calendar)
	}

	func setReferenceDay(_ day: CalendarDay?) {
		referenceClock.set(day, range: referenceRange)
		syncDockWithClock()
	}

	/// A day from the ruler, which only counts while the dock is open: a fling may still settle after it closed.
	func selectRulerDay(_ day: CalendarDay) {
		guard timeTravelDock == .open else { return }
		setReferenceDay(day)
	}

	func returnToToday() {
		referenceClock.resetToToday()
		timeTravelDock = .closed
	}

	func openTimeTravel() {
		timeTravelDock = .open
	}

	func collapseTimeTravel() {
		guard timeTravelDock == .open else { return }
		timeTravelDock = referenceClock.isShifted ? .capsule : .closed
	}

	func normalizeReferenceDay() {
		guard hasLoadedPeople else { return }
		referenceClock.normalize(range: referenceRange)
		if storedPersons.isEmpty {
			timeTravelDock = .closed
		} else {
			syncDockWithClock()
		}
	}

	/// Everyone the store holds now: a removed person whose tile is still leaving is gone already.
	var storedPersons: [Person] {
		persons.filter { $0.id != leavingID }
	}

	private func syncDockWithClock() {
		switch (referenceClock.isShifted, timeTravelDock) {
		case (false, .capsule): timeTravelDock = .closed
		case (true, .closed): timeTravelDock = .capsule
		default: break
		}
	}
}

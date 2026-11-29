import Core
import Foundation

extension PeoplePresenter {
	var referenceClock: ReferenceClock { configurator.referenceClock }

	var referenceRange: ClosedRange<CalendarDay>? {
		ReferenceClock.range(for: storedPersons, today: referenceClock.today, calendar: referenceClock.calendar)
	}

	func setReferenceDay(_ day: CalendarDay?, persist: Bool = true) {
		guard persist || timeTravelDock == .open else { return }
		referenceClock.set(day, range: referenceRange, persist: persist)
		syncDockWithClock()
	}

	func settleReferenceDay() {
		referenceClock.flushPersistence()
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
		referenceClock.flushPersistence()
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

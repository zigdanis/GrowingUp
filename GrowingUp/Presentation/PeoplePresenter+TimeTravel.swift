import Core
import Foundation

extension PeoplePresenter {
	var referenceClock: ReferenceClock { configurator.referenceClock }

	/// The days the ruler covers: from the eldest stored person's day of birth to three years past today; nil without
	/// anyone, as no clock button shows then.
	var referenceRange: ClosedRange<CalendarDay>? {
		ReferenceClock.range(for: storedPersons, today: referenceClock.today, calendar: referenceClock.calendar)
	}

	/// Moves the whole app to `day`, kept within the range; today returns to the present. With `persist` false, as on
	/// every frame of a drag along the ruler, the day is written only by `settleReferenceDay()`, and only the open dock's
	/// ruler moves it: a fling still decelerating after "Today", "Collapse" or the calendar took over changes nothing.
	/// Another day never hides: with the dock away, it shows in the capsule.
	func setReferenceDay(_ day: CalendarDay?, persist: Bool = true) {
		guard persist || timeTravelDock == .open else { return }
		referenceClock.set(day, range: referenceRange, persist: persist)
		syncDockWithClock()
	}

	/// Writes the day a drag along the ruler left in memory, as once it comes to rest or the app leaves the foreground.
	func settleReferenceDay() {
		referenceClock.flushPersistence()
	}

	/// Returns to the present, and the ruler goes away with the shifted day.
	func returnToToday() {
		referenceClock.resetToToday()
		timeTravelDock = .closed
	}

	/// Raises the dock from the clock button or the capsule.
	func openTimeTravel() {
		timeTravelDock = .open
	}

	/// Folds the dock: away in the present, into the amber capsule on another day.
	func collapseTimeTravel() {
		guard timeTravelDock == .open else { return }
		// A fling still settling as the ruler goes keeps the day it reached.
		referenceClock.flushPersistence()
		timeTravelDock = referenceClock.isShifted ? .compact : .closed
	}

	/// Keeps the saved day valid for the people now stored, as at launch, on return to the app and after every change;
	/// the dock follows a day that returned to the present. Until the people are read there is nothing to keep it valid
	/// for: an unread or unreadable library is not an empty one, so the saved day waits until the people read are in.
	func normalizeReferenceDay() {
		guard hasLoadedPeople else { return }
		referenceClock.normalize(range: referenceRange)
		if storedPersons.isEmpty {
			timeTravelDock = .closed
		} else {
			syncDockWithClock()
		}
	}

	/// The people the store holds: a removed person whose tile is still leaving is gone already.
	var storedPersons: [Person] {
		persons.filter { $0.id != leavingID }
	}

	/// The capsule follows the day: away in the present, shown on another day while the dock is closed.
	private func syncDockWithClock() {
		switch (referenceClock.isShifted, timeTravelDock) {
		case (false, .compact): timeTravelDock = .closed
		case (true, .closed): timeTravelDock = .compact
		default: break
		}
	}
}

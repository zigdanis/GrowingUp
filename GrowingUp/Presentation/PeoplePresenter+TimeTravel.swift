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
	/// every frame of a drag along the ruler, the day is written only by `settleReferenceDay()`. Another day never hides:
	/// with the dock away, it shows in the capsule.
	func setReferenceDay(_ day: CalendarDay?, persist: Bool = true) {
		referenceClock.set(day, range: referenceRange, persist: persist)
		if !referenceClock.isShifted, timeTravelDock == .compact {
			timeTravelDock = .closed
		} else if referenceClock.isShifted, timeTravelDock == .closed {
			timeTravelDock = .compact
		}
	}

	/// Moves to `day` from a frame of a drag or fling along the ruler, without writing it; see `settleScrubbedReferenceDay()`.
	/// Only the open dock's ruler moves the day: a fling still decelerating after "Today", "Collapse" or the calendar took
	/// over changes nothing.
	func scrubReferenceDay(_ day: CalendarDay) {
		guard timeTravelDock == .open else { return }
		setReferenceDay(day, persist: false)
	}

	/// Writes the day a drag along the open dock's ruler left in memory once it comes to rest; nothing once the dock has
	/// folded, whose own fold already kept what it should.
	func settleScrubbedReferenceDay() {
		guard timeTravelDock == .open else { return }
		referenceClock.flushPersistence()
	}

	/// Writes the day a drag along the ruler left in memory, as when the app leaves the foreground.
	func settleReferenceDay() {
		referenceClock.flushPersistence()
	}

	/// Midnight passed, or the clock or time zone changed, while the app was open: today moves on, and a saved day that has
	/// now arrived returns the app to the present.
	func handleDayChange() {
		referenceClock.refreshToday()
		normalizeReferenceDay()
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
		// A fling still settling as the ruler goes keeps the day it reached.
		referenceClock.flushPersistence()
		timeTravelDock = referenceClock.isShifted ? .compact : .closed
	}

	/// Starts reordering the mosaic, as a long press on a tile does; "Done" takes the time ruler's place, which folds to
	/// wait for it.
	func startReorderingUnderTimeTravel() {
		startReordering()
		if isReordering { collapseTimeTravel() }
	}

	/// Keeps the saved day valid for the people now stored, as at launch, on return to the app and after every change;
	/// the dock follows a day that returned to the present. Until the people are read there is nothing to keep it valid
	/// for: an unread or unreadable library is not an empty one, so the saved day waits until the people read are in.
	func normalizeReferenceDay() {
		guard hasLoadedPeople else { return }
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

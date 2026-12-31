import Core
import Observation

/// Time travel over the stored people: the chosen day, the days it can move to, and the dock that shows it. Another day
/// always shows in the capsule or the open dock, and the present never keeps a capsule.
@MainActor
@Observable
final class TimeTravel {
	/// The chosen day, for reading; it moves only through time travel, which keeps the dock in step.
	@ObservationIgnored let clock: ReferenceClock
	private(set) var dock = TimeTravelDockState.closed
	/// Everyone the store holds now. Asked anew each time, as the range follows them and today.
	@ObservationIgnored private let people: () -> [Person]

	init(clock: ReferenceClock, people: @escaping () -> [Person]) {
		self.clock = clock
		self.people = people
	}

	/// The days that can be chosen; nil without people, when there is no other day to look at.
	var range: ClosedRange<CalendarDay>? {
		ReferenceClock.range(for: people(), today: clock.today, calendar: clock.calendar)
	}

	func open() {
		dock = .open
	}

	func collapse() {
		guard dock == .open else { return }
		dock = clock.isShifted ? .capsule : .closed
	}

	func select(_ day: CalendarDay?) {
		clock.set(day, range: range)
		syncDockWithClock()
	}

	/// A day from the ruler, which only counts while the dock is open: a fling may still settle after it closed.
	func selectFromRuler(_ day: CalendarDay) {
		guard dock == .open else { return }
		select(day)
	}

	func returnToToday() {
		clock.resetToToday()
		dock = .closed
	}

	/// Brings the chosen day back within the range after the people or today changed. Call it only once the people are
	/// read: without anyone, it forgets the saved day.
	func normalize() {
		clock.normalize(range: range)
		if people().isEmpty {
			dock = .closed
		} else {
			syncDockWithClock()
		}
	}

	private func syncDockWithClock() {
		switch (clock.isShifted, dock) {
		case (false, .capsule): dock = .closed
		case (true, .closed): dock = .capsule
		default: break
		}
	}
}

import Core
import Foundation
import Observation

@MainActor
@Observable
final class ReferenceClock {
	static let dayKey = "growingup.referenceDay"
	/// How far the ruler reaches past the eldest person's birth, and past today.
	static let pastMonths = 50 * 12
	static let futureMonths = 50 * 12

	private(set) var day: CalendarDay?
	private(set) var didLaunchShifted: Bool
	@ObservationIgnored let calendar: Calendar
	/// Where the day is kept across launches; nil keeps it only for this launch, as in tests.
	@ObservationIgnored private let defaults: UserDefaults?
	@ObservationIgnored private let realNow: () -> Date

	init(defaults: UserDefaults? = nil, now: @escaping () -> Date = Date.init, calendar: Calendar = .autoupdatingCurrent) {
		self.defaults = defaults
		self.realNow = now
		self.calendar = calendar
		let saved = defaults?.string(forKey: Self.dayKey).flatMap(CalendarDay.init(isoString:))
		if let saved, saved != CalendarDay.today(now: now(), calendar: calendar) {
			day = saved
			didLaunchShifted = true
		} else {
			day = nil
			didLaunchShifted = false
			defaults?.removeObject(forKey: Self.dayKey)
		}
	}

	var isShifted: Bool { day != nil }

	var today: CalendarDay { CalendarDay.today(now: realNow(), calendar: calendar) }

	var currentDay: CalendarDay { day ?? today }

	static func range(for persons: [Person], today: CalendarDay, calendar: Calendar) -> ClosedRange<CalendarDay>? {
		guard let eldest = persons.map({ $0.birthDay(in: calendar) }).min() else { return nil }
		return min(eldest, today).adding(months: -pastMonths)...today.adding(months: futureMonths)
	}

	func normalize(range: ClosedRange<CalendarDay>?) {
		guard range == nil || day != nil else { return }
		let launched = didLaunchShifted
		set(day, range: range)
		didLaunchShifted = launched && isShifted
	}

	func set(_ newDay: CalendarDay?, range: ClosedRange<CalendarDay>?) {
		didLaunchShifted = false
		let clamped = newDay.flatMap { day in range.map { min(max(day, $0.lowerBound), $0.upperBound) } }
		let shifted = clamped == today ? nil : clamped
		if day != shifted { day = shifted }
		defaults?.set(day?.isoString, forKey: Self.dayKey)
	}

	func resetToToday() {
		set(nil, range: nil)
	}

	func acknowledgeRelaunch() {
		didLaunchShifted = false
	}
}

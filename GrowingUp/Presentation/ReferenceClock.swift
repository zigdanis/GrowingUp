import Core
import Foundation
import Observation

@MainActor
@Observable
final class ReferenceClock {
	static let dayKey = "growingup.referenceDay"
	static let futureMonths = 36

	private(set) var day: CalendarDay?
	private(set) var didLaunchShifted: Bool
	@ObservationIgnored let calendar: Calendar
	@ObservationIgnored private let defaults: UserDefaults
	@ObservationIgnored private let realNow: () -> Date
	@ObservationIgnored private let ephemeralSuite: String?

	convenience init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init, calendar: Calendar = .autoupdatingCurrent) {
		self.init(defaults: defaults, ephemeralSuite: nil, now: now, calendar: calendar)
	}

	private init(defaults: UserDefaults, ephemeralSuite: String?, now: @escaping () -> Date, calendar: Calendar) {
		self.defaults = defaults
		self.ephemeralSuite = ephemeralSuite
		self.realNow = now
		self.calendar = calendar
		let saved = defaults.string(forKey: Self.dayKey).flatMap(CalendarDay.init(isoString:))
		if let saved, saved != CalendarDay.today(now: now(), calendar: calendar) {
			day = saved
			didLaunchShifted = true
		} else {
			day = nil
			didLaunchShifted = false
			defaults.removeObject(forKey: Self.dayKey)
		}
	}

	static func ephemeral(now: @escaping () -> Date = Date.init, calendar: Calendar = .autoupdatingCurrent) -> ReferenceClock {
		let suite = "growingup.ephemeralReferenceClock.\(UUID().uuidString)"
		let defaults = UserDefaults(suiteName: suite) ?? .standard
		return ReferenceClock(defaults: defaults, ephemeralSuite: suite, now: now, calendar: calendar)
	}

	deinit {
		guard let ephemeralSuite else { return }
		defaults.removePersistentDomain(forName: ephemeralSuite)
	}

	var isShifted: Bool { day != nil }

	var today: CalendarDay { CalendarDay.today(now: realNow(), calendar: calendar) }

	var currentDay: CalendarDay { day ?? today }

	static func range(for persons: [Person], today: CalendarDay, calendar: Calendar) -> ClosedRange<CalendarDay>? {
		guard let eldest = persons.map({ $0.birthDay(in: calendar) }).min() else { return nil }
		return min(eldest, today)...today.adding(months: futureMonths)
	}

	func normalize(range: ClosedRange<CalendarDay>?) {
		guard range == nil || day != nil else { return }
		let launched = didLaunchShifted
		set(day, range: range)
		didLaunchShifted = launched && isShifted
	}

	func set(_ newDay: CalendarDay?, range: ClosedRange<CalendarDay>?, persist: Bool = true) {
		didLaunchShifted = false
		let clamped = newDay.flatMap { day in range.map { min(max(day, $0.lowerBound), $0.upperBound) } }
		let shifted = clamped == today ? nil : clamped
		if day != shifted { day = shifted }
		if persist { flushPersistence() }
	}

	func flushPersistence() {
		defaults.set(day?.isoString, forKey: Self.dayKey)
	}

	func resetToToday() {
		set(nil, range: nil)
	}

	func acknowledgeRelaunch() {
		didLaunchShifted = false
	}
}

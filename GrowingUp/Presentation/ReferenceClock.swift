import Core
import Foundation
import Observation

/// The day the whole app looks at people on: nil for today, the live present, or a day in the past or the near future
/// that the time ruler moved to. The mosaic, the viewer and the dock all read this one day.
///
/// The day is kept in the app's own `UserDefaults`, never the App Group the widget shares, so the widget always shows the
/// present. It survives a relaunch, which `didLaunchShifted` reports once; a saved day that has become today, or a saved
/// future day that has now arrived, returns the app to the present by itself, also when midnight passes while the app is
/// open, once `refreshToday()` hears of it.
///
/// A drag along the ruler moves the day on every frame without writing it; the day is written once the drag settles,
/// on a tap, or when the app leaves the foreground, through `flushPersistence()`.
@MainActor
@Observable
final class ReferenceClock {
	static let dayKey = "growingup.referenceDay"
	static let wasFutureKey = "growingup.referenceDayWasFuture"
	/// How far past today the ruler reaches: far enough for a child's first school day.
	static let futureMonths = 36

	/// The day looked at; nil while the app shows the present.
	private(set) var day: CalendarDay?
	/// Whether the app launched on a day other than today, which the capsule points out once.
	private(set) var didLaunchShifted: Bool
	/// Today as the clock last read it: at launch, and again on `refreshToday()`, such as when midnight passes or the
	/// time zone changes, so the views that show today redraw with it.
	private(set) var observedToday: CalendarDay
	/// The calendar and time zone that read days, as last observed, such as "gregorian America/Los_Angeles": a new time
	/// zone on the same day still changes it, so whatever reads the photos' days, which it may move, loads again.
	private(set) var calendarIdentity: String
	@ObservationIgnored let calendar: Calendar
	@ObservationIgnored private let defaults: UserDefaults
	@ObservationIgnored private let realNow: () -> Date
	/// The suite of a clock that keeps nothing, removed with the clock.
	@ObservationIgnored private let ephemeralSuite: String?
	/// Whether `day` was saved as a day in the future, kept in memory so arrival clears it even if defaults change.
	@ObservationIgnored private var savedAsFuture = false
	/// Whether `day` changed without being written yet, as during a drag along the ruler.
	@ObservationIgnored private var hasUnsavedDay = false

	convenience init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init, calendar: Calendar = .autoupdatingCurrent) {
		self.init(defaults: defaults, ephemeralSuite: nil, now: now, calendar: calendar)
	}

	private init(defaults: UserDefaults, ephemeralSuite: String?, now: @escaping () -> Date, calendar: Calendar) {
		self.defaults = defaults
		self.ephemeralSuite = ephemeralSuite
		self.realNow = now
		self.calendar = calendar
		let today = CalendarDay.today(now: now(), calendar: calendar)
		observedToday = today
		calendarIdentity = Self.identity(of: calendar)
		let saved = defaults.string(forKey: Self.dayKey).flatMap(CalendarDay.init(isoString:))
		let wasFuture = defaults.bool(forKey: Self.wasFutureKey)
		if let saved, saved != today, !(wasFuture && saved <= today) {
			day = saved
			savedAsFuture = wasFuture || saved > today
			didLaunchShifted = true
		} else {
			day = nil
			savedAsFuture = false
			didLaunchShifted = false
			defaults.removeObject(forKey: Self.dayKey)
			defaults.removeObject(forKey: Self.wasFutureKey)
		}
	}

	/// A clock that starts in the present and keeps its day only while it lives, for tests, previews and UI-test launches,
	/// so no run leaks a day into the next.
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

	/// Today, as the clock last read it; see `observedToday`.
	var today: CalendarDay { observedToday }

	/// The day the app shows: the shifted day, else today.
	var currentDay: CalendarDay { day ?? today }

	/// The instant ages are counted to: the end of the shifted day, so its birthdays count whatever their hour, else now.
	var effectiveDate: Date { day?.endOfDay(in: calendar) ?? realNow() }

	/// The days the ruler covers for `persons`: from the eldest one's day of birth to `futureMonths` past today; nil
	/// without anyone to look at.
	static func range(for persons: [Person], today: CalendarDay, calendar: Calendar = .current) -> ClosedRange<CalendarDay>? {
		guard let eldest = persons.map({ $0.birthDay(in: calendar) }).min() else { return nil }
		return min(eldest, today)...today.adding(months: futureMonths, calendar: calendar)
	}

	/// Keeps the saved day valid for `range`, as at launch and on every return to the app: without anyone it is gone, a day
	/// that became today or a future day that has arrived returns to the present, and one past either end moves to it.
	func normalize(range: ClosedRange<CalendarDay>?) {
		refreshToday()
		guard let range else {
			resetToToday()
			return
		}
		guard let saved = day else { return }
		let today = today
		if saved == today || (savedAsFuture && saved <= today) {
			resetToToday()
			return
		}
		let clamped = min(max(saved, range.lowerBound), range.upperBound)
		guard clamped != today else {
			resetToToday()
			return
		}
		guard clamped != saved else { return }
		store(clamped, today: today)
	}

	/// Reads today from the real clock again, as when midnight passed or the time zone changed while the app was open.
	func refreshToday() {
		let real = CalendarDay.today(now: realNow(), calendar: calendar)
		if real != observedToday { observedToday = real }
		let identity = Self.identity(of: calendar)
		if identity != calendarIdentity { calendarIdentity = identity }
	}

	/// The identifier and time zone of `calendar`, which an autoupdating calendar reads anew each time.
	private static func identity(of calendar: Calendar) -> String {
		"\(calendar.identifier) \(calendar.timeZone.identifier)"
	}

	/// Moves to `newDay`, kept within `range`; today, nil or no range at all returns to the present.
	///
	/// With `persist` false, as on every frame of a drag, the day changes in memory only, and `flushPersistence()` writes it,
	/// or forgets the saved day when the drag came to rest on today: a drag that only passes through today leaves the day
	/// saved before it as it was until it settles.
	func set(_ newDay: CalendarDay?, range: ClosedRange<CalendarDay>?, persist: Bool = true) {
		didLaunchShifted = false
		refreshToday()
		guard let newDay, let range else {
			returnToPresent(persist: persist)
			return
		}
		let clamped = min(max(newDay, range.lowerBound), range.upperBound)
		let today = today
		guard clamped != today else {
			returnToPresent(persist: persist)
			return
		}
		store(clamped, today: today, persist: persist)
	}

	/// Writes a day that changed in memory only, as once a drag along the ruler settles or the app leaves the foreground;
	/// a drag that settled on today forgets the saved day.
	func flushPersistence() {
		guard hasUnsavedDay else { return }
		hasUnsavedDay = false
		guard let day else {
			defaults.removeObject(forKey: Self.dayKey)
			defaults.removeObject(forKey: Self.wasFutureKey)
			return
		}
		defaults.set(day.isoString, forKey: Self.dayKey)
		defaults.set(savedAsFuture, forKey: Self.wasFutureKey)
	}

	/// Returns to the present and forgets the saved day.
	func resetToToday() {
		day = nil
		savedAsFuture = false
		didLaunchShifted = false
		hasUnsavedDay = false
		defaults.removeObject(forKey: Self.dayKey)
		defaults.removeObject(forKey: Self.wasFutureKey)
	}

	/// The relaunch reminder has been shown.
	func acknowledgeRelaunch() {
		didLaunchShifted = false
	}

	/// Returns to the present: at once with `persist`, otherwise in memory only, as a drag passing through today does,
	/// until `flushPersistence()` forgets the saved day.
	private func returnToPresent(persist: Bool) {
		guard !persist else {
			resetToToday()
			return
		}
		if day != nil { day = nil }
		savedAsFuture = false
		hasUnsavedDay = true
	}

	private func store(_ newDay: CalendarDay, today: CalendarDay, persist: Bool = true) {
		if day != newDay { day = newDay }
		savedAsFuture = newDay > today
		hasUnsavedDay = true
		if persist { flushPersistence() }
	}
}

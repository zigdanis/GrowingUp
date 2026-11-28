import Foundation

/// A day on the Gregorian calendar, such as 2026-11-28, with no time and no time zone: the day a photo was taken or the
/// day the person is looked at, which stays the same day wherever the device travels.
///
/// The components are always Gregorian, whatever calendar the device shows. A `Calendar` passed to its methods only
/// lends its time zone, which decides which day an instant falls on and when a day starts.
public struct CalendarDay: Hashable, Comparable, Sendable {
	public let year: Int
	public let month: Int
	public let day: Int

	/// The day with exactly these components; see `init?(isoString:)` for one that must exist.
	public init(year: Int, month: Int, day: Int) {
		self.year = year
		self.month = month
		self.day = day
	}

	/// The day `date` falls on in the time zone of `calendar`.
	public init(date: Date, calendar: Calendar = .current) {
		let components = Self.gregorian(like: calendar).dateComponents([.year, .month, .day], from: date)
		self.init(year: components.year ?? 1, month: components.month ?? 1, day: components.day ?? 1)
	}

	/// Reads `yyyy-MM-dd`; nil for anything else, or for a day the calendar lacks, such as February 30.
	public init?(isoString: String) {
		let parts = isoString.split(separator: "-", omittingEmptySubsequences: false)
		guard isoString.count == 10, parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
			parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
			let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
		else { return nil }
		self.init(year: year, month: month, day: day)
		guard isValid else { return nil }
	}

	/// The day today is in the time zone of `calendar`.
	public static func today(now: Date = Date(), calendar: Calendar = .current) -> CalendarDay {
		CalendarDay(date: now, calendar: calendar)
	}

	/// `yyyy-MM-dd`, as stores and backups keep it.
	public var isoString: String {
		String(format: "%04d-%02d-%02d", year, month, day)
	}

	/// Whether the Gregorian calendar has this day: month 1 to 12, and a day the month has.
	public var isValid: Bool {
		(1...12).contains(month) && day >= 1 && day <= Self.numberOfDays(inMonth: month, of: year) && year >= 1
	}

	/// The first instant of the day in the time zone of `calendar`.
	public func startOfDay(in calendar: Calendar = .current) -> Date {
		let gregorian = Self.gregorian(like: calendar)
		return gregorian.startOfDay(for: midday(in: gregorian))
	}

	/// The last whole second of the day in the time zone of `calendar`: an age counted up to it counts everything the
	/// day brings, even a birthday whose hour comes late in the day.
	public func endOfDay(in calendar: Calendar = .current) -> Date {
		let gregorian = Self.gregorian(like: calendar)
		let start = gregorian.startOfDay(for: midday(in: gregorian))
		let nextStart = gregorian.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
		return nextStart.addingTimeInterval(-1)
	}

	/// The day `days` after this one, or before it for a negative count.
	public func adding(days: Int, calendar: Calendar = .current) -> CalendarDay {
		let gregorian = Self.gregorian(like: calendar)
		let moved = gregorian.date(byAdding: .day, value: days, to: midday(in: gregorian)) ?? midday(in: gregorian)
		return CalendarDay(date: moved, calendar: gregorian)
	}

	/// The day `months` later, or earlier for a negative count, on the same day of the month, or on `targetDay` when
	/// given; a day the month lacks becomes its last day, so January 31 moves to February 28 or 29, and with
	/// `targetDay` 31 on to March 31.
	public func adding(months: Int, preservingDay targetDay: Int? = nil, calendar: Calendar = .current) -> CalendarDay {
		let gregorian = Self.gregorian(like: calendar)
		let firstOfMonth = CalendarDay(year: year, month: month, day: 1)
		let moved = gregorian.date(byAdding: .month, value: months, to: firstOfMonth.midday(in: gregorian))
		let target = moved.map { CalendarDay(date: $0, calendar: gregorian) } ?? firstOfMonth
		let lastDay = Self.numberOfDays(inMonth: target.month, of: target.year)
		return CalendarDay(year: target.year, month: target.month, day: min(max(targetDay ?? day, 1), lastDay))
	}

	/// How many days lie from this day to `other`: positive when `other` is later.
	public func days(to other: CalendarDay, calendar: Calendar = .current) -> Int {
		let gregorian = Self.gregorian(like: calendar)
		return gregorian.dateComponents([.day], from: midday(in: gregorian), to: other.midday(in: gregorian)).day ?? 0
	}

	public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
		(lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
	}

	// MARK: - Calendar

	/// Midday rather than midnight, which a daylight saving change skips in some time zones.
	private func midday(in gregorian: Calendar) -> Date {
		let components = DateComponents(year: year, month: month, day: day, hour: 12)
		return gregorian.date(from: components) ?? Date(timeIntervalSinceReferenceDate: 0)
	}

	/// The Gregorian calendar in the time zone of `calendar`.
	private static func gregorian(like calendar: Calendar) -> Calendar {
		guard calendar.identifier != .gregorian else { return calendar }
		var gregorian = Calendar(identifier: .gregorian)
		gregorian.timeZone = calendar.timeZone
		gregorian.locale = calendar.locale
		return gregorian
	}

	private static func numberOfDays(inMonth month: Int, of year: Int) -> Int {
		switch month {
		case 2: return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
		case 4, 6, 9, 11: return 30
		default: return 31
		}
	}
}

/// A day reads and writes as its `isoString`, and a string that is not a real day does not read at all.
extension CalendarDay: Codable {
	public init(from decoder: Decoder) throws {
		let container = try decoder.singleValueContainer()
		let text = try container.decode(String.self)
		guard let day = CalendarDay(isoString: text) else {
			throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a yyyy-MM-dd day")
		}
		self = day
	}

	public func encode(to encoder: Encoder) throws {
		var container = encoder.singleValueContainer()
		try container.encode(isoString)
	}
}

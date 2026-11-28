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

	/// Whether the Gregorian calendar has this day: a four-digit year from 1 to 9999, month 1 to 12, and a day the month
	/// has.
	public var isValid: Bool {
		(1...9999).contains(year) && (1...12).contains(month) && day >= 1 && day <= Self.numberOfDays(inMonth: month, of: year)
	}

	/// The first instant of the day in the time zone of `calendar`.
	public func startOfDay(in calendar: Calendar = .current) -> Date {
		let gregorian = Self.gregorian(like: calendar)
		return gregorian.startOfDay(for: midday(in: gregorian))
	}

	/// The last whole second of the day in the time zone of `calendar`: an age counted up to it counts everything the
	/// day brings, even a birthday whose hour comes late in the day.
	///
	/// The day's own interval decides it, not the start plus a day: where a daylight saving change skips midnight, as
	/// in São Paulo on 2018-11-04, the day starts at 01:00 and adding a day to that start would reach into the next day.
	public func endOfDay(in calendar: Calendar = .current) -> Date {
		let gregorian = Self.gregorian(like: calendar)
		guard let interval = gregorian.dateInterval(of: .day, for: midday(in: gregorian)) else {
			return gregorian.startOfDay(for: midday(in: gregorian)).addingTimeInterval(86_399)
		}
		return interval.end.addingTimeInterval(-1)
	}

	/// The day `days` after this one, or before it for a negative count, counted like `days(to:calendar:)` on the
	/// calendar itself, so the two always agree, even across a day a time zone skipped.
	public func adding(days: Int, calendar _: Calendar = .current) -> CalendarDay {
		CalendarDay(julianDayNumber: julianDayNumber + days)
	}

	/// The day `months` later, or earlier for a negative count, on the same day of the month, or on `targetDay` when
	/// given; a day the month lacks becomes its last day, so January 31 moves to February 28 or 29, and with
	/// `targetDay` 31 on to March 31.
	public func adding(months: Int, preservingDay targetDay: Int? = nil, calendar _: Calendar = .current) -> CalendarDay {
		let (yearShift, monthIndex) = (month - 1 + months).quotientAndRemainder(dividingBy: 12)
		let targetYear = year + yearShift + (monthIndex < 0 ? -1 : 0)
		let targetMonth = (monthIndex + 12) % 12 + 1
		let lastDay = Self.numberOfDays(inMonth: targetMonth, of: targetYear)
		return CalendarDay(year: targetYear, month: targetMonth, day: min(max(targetDay ?? day, 1), lastDay))
	}

	/// The anniversary `years` later, or earlier for a negative count, as `calendar` counts years: the day a person born
	/// on this day turns `years` old, the same day `Calendar.dateComponents([.year], from:to:)` starts counting that year.
	///
	/// On the Gregorian calendar it is the same day of the same month, a February 29 moving to February 28, counted on
	/// the calendar itself, so no daylight saving change can shift it. Any other calendar, such as the Islamic or the
	/// Hebrew one, whose years are not Gregorian years, adds its own years, and its anniversary falls on another
	/// Gregorian day each year.
	public func adding(years: Int, calendar: Calendar = .current) -> CalendarDay {
		guard calendar.identifier != .gregorian, calendar.identifier != .iso8601 else {
			return adding(months: years * 12, calendar: calendar)
		}
		guard let anniversary = calendar.date(byAdding: .year, value: years, to: startOfDay(in: calendar)) else {
			return adding(months: years * 12, calendar: calendar)
		}
		let day = CalendarDay(date: anniversary, calendar: calendar)
		return day.isValid ? day : adding(months: years * 12, calendar: calendar)
	}

	/// How many days lie from this day to `other`: positive when `other` is later.
	///
	/// Counted on the calendar itself, by Julian Day Number, so a time zone that skipped a whole day, as Samoa skipped
	/// 2011-12-30, still counts it; `calendar` is accepted for symmetry with the other methods and does not change the
	/// count.
	public func days(to other: CalendarDay, calendar _: Calendar = .current) -> Int {
		other.julianDayNumber - julianDayNumber
	}

	public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
		(lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
	}

	// MARK: - Calendar

	/// The day of the proleptic Gregorian calendar with this Julian Day Number.
	private init(julianDayNumber: Int) {
		let shifted = julianDayNumber + 32044
		let century = (4 * shifted + 3) / 146_097
		let dayOfCentury = shifted - 146_097 * century / 4
		let yearOfCentury = (4 * dayOfCentury + 3) / 1461
		let dayOfYear = dayOfCentury - 1461 * yearOfCentury / 4
		let shiftedMonth = (5 * dayOfYear + 2) / 153
		self.init(
			year: 100 * century + yearOfCentury - 4800 + shiftedMonth / 10, month: shiftedMonth + 3 - 12 * (shiftedMonth / 10),
			day: dayOfYear - (153 * shiftedMonth + 2) / 5 + 1)
	}

	/// The proleptic Gregorian Julian Day Number of the day: a running count of days that needs no time zone.
	private var julianDayNumber: Int {
		let shift = (14 - month) / 12
		let shiftedYear = year + 4800 - shift
		let shiftedMonth = month + 12 * shift - 3
		return day + (153 * shiftedMonth + 2) / 5 + 365 * shiftedYear + shiftedYear / 4 - shiftedYear / 100 + shiftedYear / 400 - 32045
	}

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

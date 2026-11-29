import Foundation

/// A day such as 2026-11-28, with no time: the day a photo was taken or the day the person is looked at.
public struct CalendarDay: Hashable, Comparable, Sendable {
	public let year: Int
	public let month: Int
	public let day: Int

	public init(year: Int, month: Int, day: Int) {
		self.year = year
		self.month = month
		self.day = day
	}

	/// The day `date` falls on in `calendar`.
	public init(date: Date, calendar: Calendar = .current) {
		let components = calendar.dateComponents([.year, .month, .day], from: date)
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

	public static func today(now: Date = Date(), calendar: Calendar = .current) -> CalendarDay {
		CalendarDay(date: now, calendar: calendar)
	}

	/// `yyyy-MM-dd`, as stores and backups keep it.
	public var isoString: String {
		String(format: "%04d-%02d-%02d", year, month, day)
	}

	/// Whether the day exists: a year from 1 to 9999, month 1 to 12, and a day the month has.
	public var isValid: Bool {
		(1...9999).contains(year) && (1...12).contains(month) && day >= 1 && day <= Self.numberOfDays(inMonth: month, of: year)
	}

	public func startOfDay(in calendar: Calendar = .current) -> Date {
		calendar.startOfDay(for: midday(in: calendar))
	}

	/// The last whole second of the day, so an age counted up to it counts a birthday whatever its hour.
	public func endOfDay(in calendar: Calendar = .current) -> Date {
		guard let interval = calendar.dateInterval(of: .day, for: midday(in: calendar)) else {
			return startOfDay(in: calendar).addingTimeInterval(86_399)
		}
		return interval.end.addingTimeInterval(-1)
	}

	/// The day `days` after this one, or before it for a negative count.
	public func adding(days: Int) -> CalendarDay {
		CalendarDay(julianDayNumber: julianDayNumber + days)
	}

	/// The day `months` later, or earlier for a negative count, on the same day of the month, or on `targetDay` when
	/// given; a day the month lacks becomes its last day, so January 31 moves to February 28 or 29.
	public func adding(months: Int, preservingDay targetDay: Int? = nil) -> CalendarDay {
		let (yearShift, monthIndex) = (month - 1 + months).quotientAndRemainder(dividingBy: 12)
		let targetYear = year + yearShift + (monthIndex < 0 ? -1 : 0)
		let targetMonth = (monthIndex + 12) % 12 + 1
		let lastDay = Self.numberOfDays(inMonth: targetMonth, of: targetYear)
		return CalendarDay(year: targetYear, month: targetMonth, day: min(max(targetDay ?? day, 1), lastDay))
	}

	/// The anniversary `years` later, or earlier for a negative count; February 29 moves to February 28.
	public func adding(years: Int) -> CalendarDay {
		adding(months: years * 12)
	}

	public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
		(lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
	}

	// MARK: - Calendar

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

	private var julianDayNumber: Int {
		let shift = (14 - month) / 12
		let shiftedYear = year + 4800 - shift
		let shiftedMonth = month + 12 * shift - 3
		return day + (153 * shiftedMonth + 2) / 5 + 365 * shiftedYear + shiftedYear / 4 - shiftedYear / 100 + shiftedYear / 400 - 32045
	}

	/// Midday rather than midnight, which a daylight saving change skips in some time zones.
	private func midday(in calendar: Calendar) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSinceReferenceDate: 0)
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

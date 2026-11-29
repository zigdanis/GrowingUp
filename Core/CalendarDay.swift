import Foundation

public struct CalendarDay: Hashable, Comparable, Sendable {
	public let year: Int
	public let month: Int
	public let day: Int

	public init(year: Int, month: Int, day: Int) {
		self.year = year
		self.month = month
		self.day = day
	}

	public init(date: Date, calendar: Calendar = .current) {
		let components = calendar.dateComponents([.year, .month, .day], from: date)
		self.init(year: components.year ?? 1, month: components.month ?? 1, day: components.day ?? 1)
	}

	public init?(isoString: String) {
		let parts = isoString.split(separator: "-", omittingEmptySubsequences: false)
		guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
			parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
			let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
		else { return nil }
		self.init(year: year, month: month, day: day)
		guard isValid else { return nil }
	}

	public static func today(now: Date = Date(), calendar: Calendar = .current) -> CalendarDay {
		CalendarDay(date: now, calendar: calendar)
	}

	public var isoString: String {
		String(format: "%04d-%02d-%02d", year, month, day)
	}

	public var isValid: Bool {
		(1...9999).contains(year) && (1...12).contains(month) && day >= 1 && day <= Self.numberOfDays(inMonth: month, of: year)
	}

	public func startOfDay(in calendar: Calendar = .current) -> Date {
		calendar.startOfDay(for: midday(in: calendar))
	}

	public func endOfDay(in calendar: Calendar = .current) -> Date {
		guard let interval = calendar.dateInterval(of: .day, for: midday(in: calendar)) else {
			return startOfDay(in: calendar).addingTimeInterval(86_399)
		}
		return interval.end.addingTimeInterval(-1)
	}

	public func adding(days: Int) -> CalendarDay {
		CalendarDay(julianDayNumber: julianDayNumber + days)
	}

	public func adding(months: Int, preservingDay targetDay: Int? = nil) -> CalendarDay {
		let (yearShift, monthIndex) = (month - 1 + months).quotientAndRemainder(dividingBy: 12)
		let targetYear = year + yearShift + (monthIndex < 0 ? -1 : 0)
		let targetMonth = (monthIndex + 12) % 12 + 1
		let lastDay = Self.numberOfDays(inMonth: targetMonth, of: targetYear)
		return CalendarDay(year: targetYear, month: targetMonth, day: min(max(targetDay ?? day, 1), lastDay))
	}

	public func adding(years: Int) -> CalendarDay {
		adding(months: years * 12)
	}

	public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
		(lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
	}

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

	public var julianDayNumber: Int {
		let shift = (14 - month) / 12
		let shiftedYear = year + 4800 - shift
		let shiftedMonth = month + 12 * shift - 3
		return day + (153 * shiftedMonth + 2) / 5 + 365 * shiftedYear + shiftedYear / 4 - shiftedYear / 100 + shiftedYear / 400 - 32045
	}

	/// Midday rather than midnight, which a daylight saving change skips in some time zones.
	private func midday(in calendar: Calendar) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSinceReferenceDate: 0)
	}

	public static func numberOfDays(inMonth month: Int, of year: Int) -> Int {
		switch month {
		case 2: return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
		case 4, 6, 9, 11: return 30
		default: return 31
		}
	}
}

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

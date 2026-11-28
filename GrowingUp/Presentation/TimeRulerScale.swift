import Core
import Foundation

/// Where days lie along the time ruler's two scales, measured in points from the start of the range, and which day lies
/// under the needle at a given scroll offset.
///
/// On the month scale each month is `monthWidth` wide and a day sits at its share of its month; on the day scale each
/// day is `dayWidth` wide, centred on its tick. Day counting is plain arithmetic on Julian day numbers, so a frame of
/// scrolling costs no calendar work.
struct TimeRulerScale: Equatable {
	static let monthWidth: CGFloat = 10
	static let dayWidth: CGFloat = 15

	let range: ClosedRange<CalendarDay>
	/// The first day's Julian day number.
	private let firstJulianDay: Int
	/// The first month as a count of months since year zero.
	private let firstMonthNumber: Int

	init(range: ClosedRange<CalendarDay>) {
		self.range = range
		firstJulianDay = Self.julianDay(of: range.lowerBound)
		firstMonthNumber = Self.monthNumber(of: range.lowerBound)
	}

	// MARK: - Months

	/// How many months the month scale shows, the first and last partly covered ones included.
	var monthCount: Int { Self.monthNumber(of: range.upperBound) - firstMonthNumber + 1 }

	/// The month scale's length in points.
	var monthLength: CGFloat { CGFloat(monthCount) * Self.monthWidth }

	/// The year and month of the month scale's `index`th month.
	func month(at index: Int) -> (year: Int, month: Int) {
		let number = firstMonthNumber + index
		return (number / 12, number % 12 + 1)
	}

	/// Where `day` sits on the month scale: within its month by the share of the month before it, plus half a day, so
	/// the 1st and the 31st both stay inside their month.
	func monthOffset(of day: CalendarDay) -> CGFloat {
		let index = Self.monthNumber(of: day) - firstMonthNumber
		let days = Self.numberOfDays(year: day.year, month: day.month)
		return (CGFloat(index) + (CGFloat(day.day) - 0.5) / CGFloat(days)) * Self.monthWidth
	}

	/// Where the month at `index` starts on the month scale.
	func monthStart(at index: Int) -> CGFloat { CGFloat(index) * Self.monthWidth }

	/// The day the month scale points at from `offset`: the month there, on `preservedDay` of it or its last day when it
	/// is shorter, kept within the range. At or past either end's own place, as when the scale is scrolled as far as it
	/// goes, it is that end itself, so the first and the last day are always reachable whatever day a drag keeps.
	func day(atMonthOffset offset: CGFloat, preservingDay preservedDay: Int) -> CalendarDay {
		if offset <= monthOffset(of: range.lowerBound) { return range.lowerBound }
		if offset >= monthOffset(of: range.upperBound) { return range.upperBound }
		let index = min(max(Int((offset / Self.monthWidth).rounded(.down)), 0), monthCount - 1)
		let (year, month) = month(at: index)
		let day = CalendarDay(year: year, month: month, day: min(max(preservedDay, 1), Self.numberOfDays(year: year, month: month)))
		return clamped(day)
	}

	/// Where the month scale settles from a fling that would stop at `offset`: on the day it then points at.
	func settledMonthOffset(_ offset: CGFloat, preservingDay preservedDay: Int) -> CGFloat {
		monthOffset(of: day(atMonthOffset: offset, preservingDay: preservedDay))
	}

	// MARK: - Days

	/// How many days the day scale shows.
	var dayCount: Int { Self.julianDay(of: range.upperBound) - firstJulianDay + 1 }

	/// The day scale's length in points, from the first day's tick to the last one's.
	var dayLength: CGFloat { CGFloat(dayCount - 1) * Self.dayWidth }

	/// The days from the start of the range to `day`.
	func dayIndex(of day: CalendarDay) -> Int { Self.julianDay(of: day) - firstJulianDay }

	/// The day `index` days into the range.
	func day(atIndex index: Int) -> CalendarDay { Self.day(julianDay: firstJulianDay + index) }

	/// Where `day`'s tick is on the day scale.
	func dayOffset(of day: CalendarDay) -> CGFloat { CGFloat(dayIndex(of: day)) * Self.dayWidth }

	/// The day whose tick is nearest to `offset` on the day scale, kept within the range: at or past either end, that end.
	func day(atDayOffset offset: CGFloat) -> CalendarDay {
		if offset <= 0 { return range.lowerBound }
		if offset >= dayLength { return range.upperBound }
		let index = min(max(Int((offset / Self.dayWidth).rounded()), 0), dayCount - 1)
		return day(atIndex: index)
	}

	/// Where the day scale settles from a fling that would stop at `offset`: on the nearest tick.
	func settledDayOffset(_ offset: CGFloat) -> CGFloat { dayOffset(of: day(atDayOffset: offset)) }

	/// `day` kept within the range.
	func clamped(_ day: CalendarDay) -> CalendarDay { min(max(day, range.lowerBound), range.upperBound) }

	// MARK: - Arithmetic

	/// The Julian day number of a Gregorian day.
	static func julianDay(of day: CalendarDay) -> Int {
		let shift = (14 - day.month) / 12
		let year = day.year + 4800 - shift
		let month = day.month + 12 * shift - 3
		return day.day + (153 * month + 2) / 5 + 365 * year + year / 4 - year / 100 + year / 400 - 32045
	}

	/// The Gregorian day of a Julian day number.
	static func day(julianDay: Int) -> CalendarDay {
		let shifted = julianDay + 32044
		let centuries = (4 * shifted + 3) / 146_097
		let dayOfCentury = shifted - 146_097 * centuries / 4
		let years = (4 * dayOfCentury + 3) / 1461
		let dayOfYear = dayOfCentury - 1461 * years / 4
		let months = (5 * dayOfYear + 2) / 153
		return CalendarDay(
			year: 100 * centuries + years - 4800 + months / 10, month: months + 3 - 12 * (months / 10),
			day: dayOfYear - (153 * months + 2) / 5 + 1)
	}

	static func numberOfDays(year: Int, month: Int) -> Int {
		let next = month == 12 ? CalendarDay(year: year + 1, month: 1, day: 1) : CalendarDay(year: year, month: month + 1, day: 1)
		return julianDay(of: next) - julianDay(of: CalendarDay(year: year, month: month, day: 1))
	}

	private static func monthNumber(of day: CalendarDay) -> Int { day.year * 12 + day.month - 1 }
}

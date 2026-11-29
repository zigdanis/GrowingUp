import Core
import Foundation

/// Where days lie along the time ruler's two scales, measured in points from the start of the range, and which day lies
/// under the needle at a given scroll offset.
///
/// On the month scale each month is `monthWidth` wide and a day sits at its share of its month; on the day scale each
/// day is `dayWidth` wide, centred on its tick.
struct TimeRulerScale: Equatable {
	static let monthWidth: CGFloat = 10
	static let dayWidth: CGFloat = 15

	let range: ClosedRange<CalendarDay>

	// MARK: - Months

	/// How many months the month scale shows, the first and last partly covered ones included.
	var monthCount: Int { Self.monthNumber(of: range.upperBound) - Self.monthNumber(of: range.lowerBound) + 1 }

	/// The month scale's length in points.
	var monthLength: CGFloat { CGFloat(monthCount) * Self.monthWidth }

	/// The year and month of the month scale's `index`th month.
	func month(at index: Int) -> (year: Int, month: Int) {
		let number = Self.monthNumber(of: range.lowerBound) + index
		return (number / 12, number % 12 + 1)
	}

	/// Where `day` sits on the month scale: within its month by the share of the month before it, plus half a day, so
	/// the 1st and the 31st both stay inside their month.
	func monthOffset(of day: CalendarDay) -> CGFloat {
		let index = Self.monthNumber(of: day) - Self.monthNumber(of: range.lowerBound)
		let days = CalendarDay.numberOfDays(inMonth: day.month, of: day.year)
		return (CGFloat(index) + (CGFloat(day.day) - 0.5) / CGFloat(days)) * Self.monthWidth
	}

	/// The day the month scale points at from `offset`: the month there, on `preservedDay` of it or its last day when it
	/// is shorter, kept within the range. At or past either end's own place, as when the scale is scrolled as far as it
	/// goes, it is that end itself, so the first and the last day are always reachable whatever day a drag keeps.
	func day(atMonthOffset offset: CGFloat, preservingDay preservedDay: Int) -> CalendarDay {
		if offset <= monthOffset(of: range.lowerBound) { return range.lowerBound }
		if offset >= monthOffset(of: range.upperBound) { return range.upperBound }
		let index = min(max(Int((offset / Self.monthWidth).rounded(.down)), 0), monthCount - 1)
		let (year, month) = month(at: index)
		let day = CalendarDay(year: year, month: month, day: min(max(preservedDay, 1), CalendarDay.numberOfDays(inMonth: month, of: year)))
		return clamped(day)
	}

	/// Where the month scale settles from a fling that would stop at `offset`: on the day it then points at.
	func settledMonthOffset(_ offset: CGFloat, preservingDay preservedDay: Int) -> CGFloat {
		monthOffset(of: day(atMonthOffset: offset, preservingDay: preservedDay))
	}

	// MARK: - Days

	/// How many days the day scale shows.
	var dayCount: Int { dayIndex(of: range.upperBound) + 1 }

	/// The day scale's length in points, from the first day's tick to the last one's.
	var dayLength: CGFloat { CGFloat(dayCount - 1) * Self.dayWidth }

	/// The days from the start of the range to `day`.
	func dayIndex(of day: CalendarDay) -> Int { day.julianDayNumber - range.lowerBound.julianDayNumber }

	/// The day `index` days into the range.
	func day(atIndex index: Int) -> CalendarDay { range.lowerBound.adding(days: index) }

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

	private static func monthNumber(of day: CalendarDay) -> Int { day.year * 12 + day.month - 1 }
}

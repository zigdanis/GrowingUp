import Core
import Foundation

struct TimeRulerScale: Equatable {
	static let monthWidth: CGFloat = 10
	static let dayWidth: CGFloat = 15

	let range: ClosedRange<CalendarDay>

	var monthCount: Int { Self.monthNumber(of: range.upperBound) - Self.monthNumber(of: range.lowerBound) + 1 }

	var monthLength: CGFloat { CGFloat(monthCount) * Self.monthWidth }

	func month(at index: Int) -> (year: Int, month: Int) {
		let number = Self.monthNumber(of: range.lowerBound) + index
		return (number / 12, number % 12 + 1)
	}

	func monthOffset(of day: CalendarDay) -> CGFloat {
		let index = Self.monthNumber(of: day) - Self.monthNumber(of: range.lowerBound)
		let days = CalendarDay.numberOfDays(inMonth: day.month, of: day.year)
		return (CGFloat(index) + (CGFloat(day.day) - 0.5) / CGFloat(days)) * Self.monthWidth
	}

	func day(atMonthOffset offset: CGFloat, preservingDay preservedDay: Int) -> CalendarDay {
		if offset <= monthOffset(of: range.lowerBound) { return range.lowerBound }
		if offset >= monthOffset(of: range.upperBound) { return range.upperBound }
		let (year, month) = month(at: Int((offset / Self.monthWidth).rounded(.down)))
		let day = CalendarDay(year: year, month: month, day: min(preservedDay, CalendarDay.numberOfDays(inMonth: month, of: year)))
		return clamped(day)
	}

	func settledMonthOffset(_ offset: CGFloat, preservingDay preservedDay: Int) -> CGFloat {
		monthOffset(of: day(atMonthOffset: offset, preservingDay: preservedDay))
	}

	var dayCount: Int { dayIndex(of: range.upperBound) + 1 }

	var dayLength: CGFloat { CGFloat(dayCount - 1) * Self.dayWidth }

	func dayIndex(of day: CalendarDay) -> Int { day.julianDayNumber - range.lowerBound.julianDayNumber }

	func day(atIndex index: Int) -> CalendarDay { range.lowerBound.adding(days: index) }

	func dayOffset(of day: CalendarDay) -> CGFloat { CGFloat(dayIndex(of: day)) * Self.dayWidth }

	func day(atDayOffset offset: CGFloat) -> CalendarDay {
		if offset <= 0 { return range.lowerBound }
		if offset >= dayLength { return range.upperBound }
		return day(atIndex: Int((offset / Self.dayWidth).rounded()))
	}

	func settledDayOffset(_ offset: CGFloat) -> CGFloat { dayOffset(of: day(atDayOffset: offset)) }

	func clamped(_ day: CalendarDay) -> CalendarDay { min(max(day, range.lowerBound), range.upperBound) }

	private static func monthNumber(of day: CalendarDay) -> Int { day.year * 12 + day.month - 1 }
}

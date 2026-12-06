import Core
import Foundation

struct TimeRulerScale: Equatable {
	static let dayWidth: CGFloat = 15

	let range: ClosedRange<CalendarDay>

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
}

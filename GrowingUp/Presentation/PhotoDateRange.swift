import Core
import Foundation

/// The dates a person's photo can be given: any day from ten months before birth, so an ultrasound can be dated, up to
/// today, or an age from under a year up to the person's current age.
struct PhotoDateRange {
	let birthday: Date
	let today: CalendarDay
	let calendar: Calendar
	let birthDay: CalendarDay
	let earliestDay: CalendarDay

	init(birthday: Date, today: CalendarDay, calendar: Calendar) {
		self.birthday = birthday
		self.today = today
		self.calendar = calendar
		birthDay = CalendarDay(date: birthday, calendar: calendar)
		earliestDay = birthDay.adding(months: -10)
	}

	var years: ClosedRange<Int> { earliestDay.year...today.year }

	var ages: ClosedRange<Int> { 0...max(0, completedYears(on: today)) }

	func clampedYear(_ year: Int) -> Int { Self.clamped(year, to: years) }

	func clampedAge(_ years: Int) -> Int { Self.clamped(years, to: ages) }

	/// The day the day picker shows for `draft`: its own day, else the day the photo was recorded, else today, kept
	/// within the range.
	func shownDay(of draft: PersonPhotoDraft) -> CalendarDay {
		let shown = (draft.precision == .day ? draft.takenDay : nil) ?? draft.exifDay ?? today
		return min(max(shown, earliestDay), today)
	}

	/// Whether the month grid offers `month` of `year`: it has to start no later than today and end no earlier than the
	/// earliest day.
	func allowsMonth(_ month: Int, of year: Int) -> Bool {
		let first = CalendarDay(year: year, month: month, day: 1)
		return first <= today && CalendarDay(year: earliestDay.year, month: earliestDay.month, day: 1) <= first
	}

	/// The age the age wheel starts at for `draft`: its own age, else its age on the day it is dated to, or under a year
	/// when it is undated or dated before birth.
	func startingAge(of draft: PersonPhotoDraft) -> Int {
		if let years = draft.ageYears { return clampedAge(years) }
		guard let anchor = draft.photo.anchorDay(birthday: birthDay), anchor > birthDay else { return ages.lowerBound }
		return clampedAge(completedYears(on: anchor))
	}

	private func completedYears(on day: CalendarDay) -> Int {
		calendar.dateComponents([.year], from: birthday, to: day.endOfDay(in: calendar)).year ?? 0
	}

	private static func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
		min(max(value, range.lowerBound), range.upperBound)
	}
}

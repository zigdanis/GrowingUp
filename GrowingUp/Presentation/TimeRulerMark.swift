import Core
import Foundation

struct TimeRulerMark: Equatable {
	let day: CalendarDay
	let isBirthday: Bool
	let isExact: Bool
	let isActive: Bool

	static func marks(
		for persons: [Person], in range: ClosedRange<CalendarDay>, activePhotoID: UUID?, calendar: Calendar
	) -> [TimeRulerMark] {
		var marks: [TimeRulerMark] = []
		for person in persons {
			let birth = person.birthDay(in: calendar)
			for photo in person.photos {
				guard let day = photo.anchorDay(birthday: birth), range.contains(day) else { continue }
				marks.append(
					TimeRulerMark(
						day: day, isBirthday: false, isExact: photo.precision == .day, isActive: photo.id == activePhotoID))
			}
			if range.contains(birth) {
				marks.append(birthday(on: birth))
			}
			guard persons.count == 1 else { continue }
			for years in 1... {
				let anniversary = birth.adding(years: years)
				guard anniversary <= range.upperBound else { break }
				if range.contains(anniversary) { marks.append(birthday(on: anniversary)) }
			}
		}
		// The ruler draws marks in order, so a photo's dot lies over a birthday of the same day.
		return marks.sorted { ($0.day, $0.isBirthday ? 0 : 1) < ($1.day, $1.isBirthday ? 0 : 1) }
	}

	private static func birthday(on day: CalendarDay) -> TimeRulerMark {
		TimeRulerMark(day: day, isBirthday: true, isExact: true, isActive: false)
	}
}

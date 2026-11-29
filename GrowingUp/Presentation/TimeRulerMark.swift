import Core
import Foundation

struct TimeRulerMark: Identifiable, Equatable {
	let id: String
	let day: CalendarDay
	let isBirthday: Bool
	let isDayOfBirth: Bool
	let isExact: Bool
	let isActive: Bool
	let spanDays: Int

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
						id: "photo.\(photo.id.uuidString)", day: day, isBirthday: false, isDayOfBirth: false, isExact: photo.precision == .day,
						isActive: photo.id == activePhotoID, spanDays: span(of: photo.precision)))
			}
			if range.contains(birth) {
				marks.append(birthday(of: person, on: birth, isDayOfBirth: true))
			}
			guard persons.count == 1 else { continue }
			for years in 1... {
				let anniversary = birth.adding(years: years)
				guard anniversary <= range.upperBound else { break }
				if range.contains(anniversary) { marks.append(birthday(of: person, on: anniversary, isDayOfBirth: false)) }
			}
		}
		return marks.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
	}

	private static func birthday(of person: Person, on day: CalendarDay, isDayOfBirth: Bool) -> TimeRulerMark {
		TimeRulerMark(
			id: "birthday.\(person.id.uuidString).\(day.isoString)", day: day, isBirthday: true, isDayOfBirth: isDayOfBirth, isExact: true,
			isActive: false, spanDays: 0)
	}

	private static func span(of precision: PhotoDatePrecision) -> Int {
		switch precision {
		case .month: 30
		case .year, .age: 365
		case .day, .none: 0
		}
	}
}

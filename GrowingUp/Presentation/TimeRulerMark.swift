import Core
import Foundation

/// A mark on the time ruler between its ticks: a photo, as a solid dot when dated to the day or a ring when only its
/// month, year or age is known, or a birthday, as a diamond. A tap on a mark moves the ruler to its day.
struct TimeRulerMark: Identifiable, Equatable {
	let id: String
	/// The day the mark stands on: the day a photo shows from, or the birthday.
	let day: CalendarDay
	/// A day of birth or one of its anniversaries, drawn as a diamond; otherwise a photo.
	let isBirthday: Bool
	/// For a birthday, whether it is the day of birth itself, which the month scale shows too.
	let isBirth: Bool
	/// For a photo, whether it is dated to the day, a solid dot, rather than approximately, a ring.
	let isExact: Bool
	/// For a photo, whether it is the one the screen shows now.
	let isActive: Bool
	/// For an approximate photo, how many days its date may reach past `day`, which a hairline after the ring shows.
	let spanDays: Int

	/// The marks for `persons` across `range`: every dated photo, every day of birth and, for a single person as on their
	/// page, every birthday of theirs. The photo `activePhotoID` names glows.
	static func marks(
		for persons: [Person], in range: ClosedRange<CalendarDay>, today: CalendarDay, activePhotoID: UUID? = nil,
		calendar: Calendar = .current
	) -> [TimeRulerMark] {
		var marks: [TimeRulerMark] = []
		for person in persons {
			let birth = person.birthDay(in: calendar)
			for photo in person.photos {
				guard let day = photo.anchorDay(birthday: birth, today: today, calendar: calendar), range.contains(day) else { continue }
				marks.append(
					TimeRulerMark(
						id: "photo.\(photo.id.uuidString)", day: day, isBirthday: false, isBirth: false, isExact: photo.precision == .day,
						isActive: photo.id == activePhotoID, spanDays: span(of: photo.precision)))
			}
			if range.contains(birth) {
				marks.append(birthday(of: person, on: birth, isBirth: true))
			}
			guard persons.count == 1 else { continue }
			var years = 1
			while true {
				let anniversary = birth.adding(months: years * 12, calendar: calendar)
				guard anniversary <= range.upperBound else { break }
				if range.contains(anniversary) { marks.append(birthday(of: person, on: anniversary, isBirth: false)) }
				years += 1
			}
		}
		return marks.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
	}

	private static func birthday(of person: Person, on day: CalendarDay, isBirth: Bool) -> TimeRulerMark {
		TimeRulerMark(
			id: "birthday.\(person.id.uuidString).\(day.isoString)", day: day, isBirthday: true, isBirth: isBirth, isExact: true,
			isActive: false, spanDays: 0)
	}

	/// How far an approximate date may reach: a month, or a year for a year or an age.
	private static func span(of precision: PhotoDatePrecision) -> Int {
		switch precision {
		case .month: 30
		case .year, .age: 365
		case .day, .none: 0
		}
	}
}

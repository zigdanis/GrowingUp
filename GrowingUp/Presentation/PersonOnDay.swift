import Core
import Foundation

/// A person as they are on a day chosen by travelling in time: born yet or not, how old or how far from birth, and whether
/// a photo of theirs is from later than that day.
///
/// The mosaic tile and the person's page both ask this value, so they cannot disagree about the same day.
struct PersonOnDay: Equatable {
	let person: Person
	let day: CalendarDay
	let calendar: Calendar

	var birthDay: CalendarDay {
		person.birthDay(in: calendar)
	}

	var isUnborn: Bool {
		day < birthDay
	}

	/// In whole days: the wait until birth before it, and the age reached by the end of the day from then on.
	var summary: AgeSummary {
		isUnborn
			? TimeTravelFormat.span(from: day, to: birthDay, calendar: calendar)
			: TimeTravelFormat.age(of: person.birthday, on: day, calendar: calendar)
	}

	/// Whether the photo with this picture is from later than the day. Before birth that includes an undated photo, which
	/// has no `laterPhotoLabel`.
	func isLater(_ pictureID: UUID?) -> Bool {
		person.isPicture(pictureID, takenAfter: day, calendar: calendar)
	}

	/// When the photo with this picture was taken, such as "18 years", while it is from later than the day.
	func laterPhotoLabel(_ pictureID: UUID?, locale: Locale) -> String? {
		guard isLater(pictureID), let photo = person.photo(withPicture: pictureID) else { return nil }
		return TimeTravelFormat.photoAge(photo, of: person, locale: locale, calendar: calendar)
	}
}

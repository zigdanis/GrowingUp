import Core
import Foundation

/// The one rule for which picture shows a person, in their mosaic tile and on their page alike: the portrait app photo,
/// else the square widget photo; a person neither of them loads for shows their monogram.
///
/// On another day the photo of that day shows instead, and nobody before they were born.
enum PersonPictureCandidates {
	/// The stored pictures to try in turn, best first, each once.
	static func ids(of person: Person) -> [UUID] {
		unique([person.appPicId, person.widgetPicId])
	}

	/// The stored pictures to try in turn on `referenceDay`, or today for nil.
	///
	/// Today it is the primary photo, then the main and widget pictures. Before the day of birth there is nothing, so the
	/// monogram stands in; after it, the photo of that day, or for a person without a photo timeline their main and widget
	/// pictures. A photo of the day that fails to load gives way to the monogram, never to a photo of another day.
	static func ids(of person: Person, on referenceDay: CalendarDay?, today: CalendarDay, calendar: Calendar = .current) -> [UUID] {
		guard let day = referenceDay else {
			return unique([person.primaryPhoto(today: today, calendar: calendar)?.appPicId, person.appPicId, person.widgetPicId])
		}
		guard day >= person.birthDay(in: calendar) else { return [] }
		if let photo = person.photo(for: day, today: today, calendar: calendar) { return [photo.appPicId] }
		return person.photos.isEmpty ? unique([person.appPicId, person.widgetPicId]) : []
	}

	private static func unique(_ ids: [UUID?]) -> [UUID] {
		var unique: [UUID] = []
		for id in ids.compactMap({ $0 }) where !unique.contains(id) {
			unique.append(id)
		}
		return unique
	}
}

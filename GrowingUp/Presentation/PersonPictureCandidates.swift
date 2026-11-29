import Core
import Foundation

/// The one rule for which picture shows a person, in their mosaic tile and on their page alike: the portrait app photo,
/// else the square widget photo; a person neither of them loads for shows their monogram.
///
/// On another day the photo of that day shows instead, and nobody before they were born.
enum PersonPictureCandidates {
	/// The stored pictures to try in turn, best first, each once.
	static func ids(of person: Person) -> [UUID] {
		var ids: [UUID] = []
		for id in [person.appPicId, person.widgetPicId].compactMap({ $0 }) where !ids.contains(id) {
			ids.append(id)
		}
		return ids
	}

	/// The stored pictures to try in turn on `referenceDay`, or today for nil: nothing before the day of birth, so the
	/// monogram stands in, and on another day the photo of that day alone, which gives way to the monogram, never to a
	/// photo of another day.
	static func ids(of person: Person, on referenceDay: CalendarDay?, calendar: Calendar = .current) -> [UUID] {
		guard let day = referenceDay else { return ids(of: person) }
		guard day >= person.birthDay(in: calendar) else { return [] }
		guard let photo = person.photo(on: day, calendar: calendar) else { return ids(of: person) }
		return [photo.appPicId]
	}

}

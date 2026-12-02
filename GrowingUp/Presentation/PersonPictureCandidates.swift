import Core
import Foundation

/// The one rule for which picture shows a person, in their mosaic tile and on their page alike: the portrait app photo,
/// else the square widget photo; a person neither of them loads for shows their monogram.
enum PersonPictureCandidates {
	/// The stored pictures to try in turn, best first, each once.
	static func ids(of person: Person) -> [UUID] {
		var ids: [UUID] = []
		for id in [person.appPicId, person.widgetPicId].compactMap({ $0 }) where !ids.contains(id) {
			ids.append(id)
		}
		return ids
	}

	/// The pictures for `referenceDay`: the photo of that day, and before birth the earliest one, which then shows as a
	/// photo from later. Someone born later without a dated photo shows their monogram.
	static func ids(of person: Person, on referenceDay: CalendarDay?, calendar: Calendar = .current) -> [UUID] {
		guard let day = referenceDay else { return ids(of: person) }
		if let photo = person.photo(on: day, calendar: calendar) { return [photo.appPicId] }
		return day >= person.birthDay(in: calendar) ? ids(of: person) : []
	}
}

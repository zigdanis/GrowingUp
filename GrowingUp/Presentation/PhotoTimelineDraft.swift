import Core
import Foundation

struct PhotoTimelineDraft: Equatable {
	private(set) var photos: [PersonPhotoDraft]
	private(set) var selectedID: UUID?

	init(person: Person?) {
		photos = person?.photos.map(PersonPhotoDraft.init) ?? []
		selectedID = person?.photo(on: nil)?.id ?? photos.last?.id
	}

	var selected: PersonPhotoDraft? {
		photos.first { $0.id == selectedID }
	}

	func ordered(birthday: CalendarDay, calendar: Calendar = .current) -> [PersonPhotoDraft] {
		PersonPhoto.timeline(of: photos.map(\.photo), birthday: birthday, calendar: calendar).compactMap { photo in
			photos.first { $0.id == photo.id }
		}
	}

	func primary(birthday: CalendarDay, calendar: Calendar = .current) -> PersonPhotoDraft? {
		ordered(birthday: birthday, calendar: calendar).last
	}

	mutating func select(_ id: UUID?) {
		selectedID = photos.contains { $0.id == id } ? id : nil
		releaseStagedPixels()
	}

	mutating func add(_ draft: PersonPhotoDraft) {
		append(draft)
		select(draft.id)
	}

	/// Adds a photo without showing it, as a batch import does until its last photo is in.
	mutating func append(_ draft: PersonPhotoDraft) {
		photos.append(draft)
	}

	mutating func remove(_ id: UUID, birthday: CalendarDay, calendar: Calendar = .current) {
		photos.removeAll { $0.id == id }
		guard selectedID == id || selectedID == nil else { return }
		select(primary(birthday: birthday, calendar: calendar)?.id)
	}

	mutating func update(_ id: UUID, _ change: (inout PersonPhotoDraft) -> Void) {
		guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
		change(&photos[index])
	}

	mutating func stageOriginal(_ id: UUID, at url: URL) {
		for index in photos.indices where photos[index].originalImage?.id == id {
			photos[index].originalImage?.stagedOriginalURL = url
		}
		releaseStagedPixels()
	}

	private mutating func releaseStagedPixels() {
		for index in photos.indices where photos[index].id != selectedID && photos[index].originalImage?.stagedOriginalURL != nil {
			photos[index].originalImage?.uiImage = nil
		}
	}
}

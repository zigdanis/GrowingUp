import Core
import Foundation

/// The photo timeline an editing session changes: every photo of the person and the one selected for framing.
struct PhotoTimelineDraft: Equatable {
	/// The photos in the order they were kept.
	private(set) var photos: [PersonPhotoDraft]
	/// The photo being framed; nil without one.
	private(set) var selectedID: UUID?

	/// The timeline of `person`, or an empty one for a new person, with their stored primary photo selected.
	init(person: Person?) {
		photos = person?.photos.map(PersonPhotoDraft.init) ?? []
		selectedID = person?.photo(on: nil)?.id ?? photos.last?.id
	}

	var selected: PersonPhotoDraft? {
		photos.first { $0.id == selectedID }
	}

	/// The photos in timeline order; see `PersonPhoto.timeline(of:birthday:calendar:)`.
	func ordered(birthday: CalendarDay, calendar: Calendar = .current) -> [PersonPhotoDraft] {
		PersonPhoto.timeline(of: photos.map(\.photo), birthday: birthday, calendar: calendar).compactMap { photo in
			photos.first { $0.id == photo.id }
		}
	}

	/// The photo that stands for the person today and on the widget: the latest on the timeline.
	func primary(birthday: CalendarDay, calendar: Calendar = .current) -> PersonPhotoDraft? {
		ordered(birthday: birthday, calendar: calendar).last
	}

	// MARK: - Changes

	mutating func select(_ id: UUID?) {
		selectedID = photos.contains { $0.id == id } ? id : nil
		releaseStagedPixels()
	}

	mutating func add(_ draft: PersonPhotoDraft) {
		photos.append(draft)
		select(draft.id)
	}

	/// Removes the photo with `id`; a removed selection moves to the photo that is primary without it.
	mutating func remove(_ id: UUID, birthday: CalendarDay, calendar: Calendar = .current) {
		photos.removeAll { $0.id == id }
		guard selectedID == id || selectedID == nil else { return }
		select(primary(birthday: birthday, calendar: calendar)?.id)
	}

	mutating func update(_ id: UUID, _ change: (inout PersonPhotoDraft) -> Void) {
		guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
		change(&photos[index])
	}

	/// Notes that the new original `id` now waits in the file at `url`, and lets go of its pixels unless its photo is
	/// being framed; see `StagedOriginalStore`.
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

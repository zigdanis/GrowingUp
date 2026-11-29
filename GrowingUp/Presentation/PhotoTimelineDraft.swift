import Core
import Foundation

/// The photo timeline an editing session changes: every photo of the person and the one selected for framing.
///
/// The selected photo's pictures live in `appImage` and `originalImage` while it is framed, as the single photo did
/// before timelines; `photos` reads them back into the timeline, and a nil `appImage` leaves the selected photo out.
/// Setting the same pictures again therefore restores the timeline exactly, so a draft changed and changed back is clean.
struct PhotoTimelineDraft: Equatable {
	/// The photos as last written back; the selected photo's newer pictures are in `appImage` and `originalImage`.
	private var stored: [PersonPhotoDraft]
	/// The photo being framed; nil without one.
	private(set) var selectedID: UUID?
	/// The selected photo's portrait picture, with the region of its original it shows.
	var appImage: PersonImage?
	/// The selected photo as it was picked; nil for one picked before originals were kept.
	var originalImage: PersonImage?
	/// When a picture set without a selected photo, as by a test, counts as added.
	private let now: Date

	/// The timeline of `person`, or an empty one for a new person, with their stored primary photo selected.
	init(person: Person?, now: Date) {
		stored = person?.photos.map(PersonPhotoDraft.init) ?? []
		self.now = now
		select(person?.photo(on: nil)?.id ?? stored.last?.id)
	}

	/// Every photo with the selected one's current pictures, in the order they were kept.
	var photos: [PersonPhotoDraft] {
		var result: [PersonPhotoDraft] = []
		var hasSelected = false
		for draft in stored {
			guard draft.id == selectedID else {
				result.append(draft)
				continue
			}
			hasSelected = true
			guard let appImage else { continue }
			var current = draft
			current.appImage = appImage
			current.originalImage = originalImage
			result.append(current)
		}
		if !hasSelected, let appImage {
			result.append(PersonPhotoDraft(id: appImage.id, appImage: appImage, originalImage: originalImage, addedAt: now))
		}
		return result
	}

	/// The photo being framed, with its current pictures.
	var selected: PersonPhotoDraft? {
		photos.first { $0.id == (selectedID ?? appImage?.id) }
	}

	/// The photos in timeline order; see `PersonPhoto.timeline(of:birthday:calendar:)`.
	func ordered(birthday: CalendarDay, calendar: Calendar = .current) -> [PersonPhotoDraft] {
		let drafts = photos
		return PersonPhoto.timeline(of: drafts.map(\.photo), birthday: birthday, calendar: calendar).compactMap { photo in
			drafts.first { $0.id == photo.id }
		}
	}

	/// The photo that stands for the person today and on the widget: the latest on the timeline.
	func primary(birthday: CalendarDay, calendar: Calendar = .current) -> PersonPhotoDraft? {
		ordered(birthday: birthday, calendar: calendar).last
	}

	// MARK: - Changes

	/// Selects the photo with `id` for framing, writing the previous one's pictures back first; nil selects none.
	mutating func select(_ id: UUID?) {
		commit()
		assignSelection(id)
	}

	/// Adds `draft` to the timeline and selects it.
	mutating func add(_ draft: PersonPhotoDraft) {
		commit()
		stored.append(draft)
		assignSelection(draft.id)
	}

	/// Puts `draft` in place of the selected photo, or adds it without one, and selects it.
	mutating func replaceSelected(with draft: PersonPhotoDraft) {
		commit()
		if let index = stored.firstIndex(where: { $0.id == selectedID }) {
			stored[index] = draft
		} else {
			stored.append(draft)
		}
		assignSelection(draft.id)
	}

	/// Removes the photo with `id`; a removed selection moves to the photo that is primary without it.
	mutating func remove(_ id: UUID, birthday: CalendarDay, calendar: Calendar = .current) {
		commit()
		stored.removeAll { $0.id == id }
		guard selectedID == id || selectedID == nil else { return }
		assignSelection(nil)
		assignSelection(primary(birthday: birthday, calendar: calendar)?.id)
	}

	/// Sets `selectedID` and its live pictures from `stored` without running `commit()` again.
	private mutating func assignSelection(_ id: UUID?) {
		guard let id, let draft = stored.first(where: { $0.id == id }) else {
			selectedID = nil
			appImage = nil
			originalImage = nil
			return
		}
		selectedID = id
		appImage = draft.appImage
		originalImage = draft.originalImage
		releaseStagedPixels()
	}

	/// Notes that the new original `id` now waits in the file at `url`, and lets go of its pixels unless its photo is
	/// being framed; see `StagedOriginalStore`.
	mutating func stageOriginal(_ id: UUID, at url: URL) {
		if originalImage?.id == id { originalImage?.stagedOriginalURL = url }
		for index in stored.indices where stored[index].originalImage?.id == id {
			stored[index].originalImage?.stagedOriginalURL = url
		}
		releaseStagedPixels()
	}

	/// Drops the decoded pixels of every staged original but the selected photo's, which is read again from its file
	/// when it is next framed.
	private mutating func releaseStagedPixels() {
		for index in stored.indices where stored[index].id != selectedID && stored[index].originalImage?.stagedOriginalURL != nil {
			stored[index].originalImage?.uiImage = nil
		}
	}

	/// Changes the photo with `id` in place, such as its date.
	mutating func update(_ id: UUID, _ change: (inout PersonPhotoDraft) -> Void) {
		commit()
		guard let index = stored.firstIndex(where: { $0.id == id }) else { return }
		change(&stored[index])
		if id == selectedID {
			appImage = stored[index].appImage
			originalImage = stored[index].originalImage
		}
	}

	/// Writes the selected photo's pictures back into the timeline; a picture set without a selection becomes selected.
	private mutating func commit() {
		let current = photos
		stored = current
		if let selectedID, !current.contains(where: { $0.id == selectedID }) { self.selectedID = nil }
		if selectedID == nil, let appImage, current.contains(where: { $0.id == appImage.id }) { selectedID = appImage.id }
		if selectedID == nil {
			appImage = nil
			originalImage = nil
		}
	}
}

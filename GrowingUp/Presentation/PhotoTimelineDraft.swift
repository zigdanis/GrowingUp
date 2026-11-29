import Core
import Foundation

/// The photo timeline an editing session changes: every photo of the person, the one selected for framing, and which
/// photo the widget picture was framed from.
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
	/// The photo the widget picture was framed from, which follows the primary photo; nil without one.
	private(set) var widgetPhotoID: UUID?
	/// Whether the widget picture was derived from the primary photo in this session, so a new framing of that photo
	/// takes it along. A widget picture framed by hand, or one saved earlier, is never re-derived that way.
	private(set) var widgetIsDerived = false
	/// The widget picture last framed or derived from each photo in this session, the saved one included, so a photo that
	/// becomes primary again gets its own circle back rather than a new centred one.
	private var widgetPictures: [UUID: PersonImage] = [:]
	/// The photos whose picture in `widgetPictures` was derived rather than framed by hand or saved earlier.
	private var derivedWidgetPhotoIDs: Set<UUID> = []
	/// The age each photo dated by one was given, as it was saved or last dated in this session, which a younger birthday
	/// may bring down for now; a birthday moved back gives it back. See `requestedAgeYears(of:)`.
	private var requestedAges: [UUID: Int] = [:]
	/// When a picture set without a selected photo, as by a test, counts as added.
	private let now: Date
	/// The photo whose portrait the person was saved with, which stands for them while the photos keep the dates they
	/// were saved with; nil for a new person or one whose saved portrait no photo has. See `primary(birthday:today:calendar:keepsSaved:)`.
	private let savedPrimaryID: UUID?
	/// The photos as the person was saved with them, by identity, whose dates decide the primary photo.
	private let savedPhotos: [UUID: PersonPhotoDraft]

	/// The timeline of `person`, or an empty one for a new person, with the primary photo selected. A person saved
	/// before photos had a timeline has their one picture as an undated photo, as the store reads it.
	///
	/// The photo whose portrait the person was saved with is selected, and their saved widget picture belongs to it: it
	/// stays primary, however the photos rank here and now, until the session changes a date or the photos; see
	/// `primary(birthday:today:calendar:keepsSaved:)`. A photo that becomes primary then gets its own circle; see
	/// `PersonEditorPresenter.deriveWidgetPictureForPrimaryIfNeeded()`.
	init(person: Person?, now: Date, calendar: Calendar = .current) {
		var drafts = person?.photos.map(PersonPhotoDraft.init) ?? []
		if drafts.isEmpty, let person, let appPicId = person.appPicId {
			let legacy = PersonPhoto.legacy(
				appPicId: appPicId, originalPicId: person.originalPicId, appPicCrop: person.appPicCrop, addedAt: person.createdDate)
			drafts = [PersonPhotoDraft(legacy)]
		}
		stored = drafts
		self.now = now
		for draft in drafts where draft.precision == .age {
			requestedAges[draft.id] = draft.ageYears
		}
		let primary = person.flatMap {
			PersonPhoto.primary(of: drafts.map(\.photo), birthday: $0.birthDay(in: calendar), today: .today(now: now, calendar: calendar), calendar: calendar)
		}
		let savedPrimaryID = drafts.first { $0.appImage.id == person?.appPicId }?.id
		self.savedPrimaryID = savedPrimaryID
		savedPhotos = Dictionary(drafts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		let framedFrom = savedPrimaryID ?? primary?.id
		widgetPhotoID = framedFrom
		if let framedFrom, let saved = PersonImage(id: person?.widgetPicId, crop: person?.widgetPicCrop) { widgetPictures[framedFrom] = saved }
		select(framedFrom)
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

	/// The photos in timeline order: dated ones from the earliest, then undated ones as they were added.
	func ordered(birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> [PersonPhotoDraft] {
		let drafts = photos
		return PersonPhoto.timeline(of: drafts.map(\.photo), birthday: birthday, today: today, calendar: calendar).compactMap { photo in
			drafts.first { $0.id == photo.id }
		}
	}

	/// The photo that stands for the person today and on the widget: the latest dated one, else the undated one added last.
	///
	/// While `keepsSaved`, as with the birthday the person was saved with, and while every photo keeps the date it was
	/// saved with, it is the photo the person was saved with, as `Person.primaryPhoto(today:calendar:)` reads it: the
	/// ranking may read differently here and now, as after a flight across time zones, but nothing the session changed
	/// moves the person's main and widget pictures to another photo.
	func primary(birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current, keepsSaved: Bool = false) -> PersonPhotoDraft? {
		let drafts = photos
		if keepsSaved, let savedPrimaryID, let saved = drafts.first(where: { $0.id == savedPrimaryID }), ranksAsSaved(drafts) {
			return saved
		}
		let primary = PersonPhoto.primary(of: drafts.map(\.photo), birthday: birthday, today: today, calendar: calendar)
		return drafts.first { $0.id == primary?.id }
	}

	/// Whether `drafts` are the saved photos with the dates they were saved with, whatever their pictures now are, which a
	/// new framing changes but which never rank one photo above another.
	private func ranksAsSaved(_ drafts: [PersonPhotoDraft]) -> Bool {
		drafts.count == savedPhotos.count
			&& drafts.allSatisfy { draft in
				guard let saved = savedPhotos[draft.id] else { return false }
				return saved.precision == draft.precision && saved.takenDay == draft.takenDay && saved.ageYears == draft.ageYears
					&& saved.source == draft.source && saved.addedAt == draft.addedAt
			}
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
			requestedAges[stored[index].id] = nil
			stored[index] = draft
		} else {
			stored.append(draft)
		}
		assignSelection(draft.id)
	}

	/// Removes the photo with `id`, and the widget picture kept for it; a removed selection moves to the photo that is
	/// primary without it.
	mutating func remove(_ id: UUID, birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current) {
		commit()
		stored.removeAll { $0.id == id }
		forgetWidgetPicture(of: id)
		requestedAges[id] = nil
		guard selectedID == id || selectedID == nil else { return }
		assignSelection(nil)
		assignSelection(primary(birthday: birthday, today: today, calendar: calendar)?.id)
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

	// MARK: - Requested ages

	/// The age the photo with `id` was dated at, as it was saved or last dated in this session, before any birthday the
	/// person has not reached it with brought it down; nil for a photo not dated by an age.
	func requestedAgeYears(of id: UUID) -> Int? {
		requestedAges[id]
	}

	/// Notes the date the photo with `id` was given by hand: an age it should keep whenever the birthday allows, or for
	/// any other date, none.
	mutating func noteRequestedDate(of id: UUID, precision: PhotoDatePrecision, ageYears: Int?) {
		requestedAges[id] = precision == .age ? ageYears : nil
	}

	// MARK: - Widget picture

	/// Notes `image` as the widget picture framed, or derived when `isDerived`, from the photo with `id`, which the widget
	/// now follows; nil for both leaves the widget without a picture.
	mutating func setWidgetPicture(_ image: PersonImage?, of id: UUID?, isDerived: Bool) {
		widgetPhotoID = id
		widgetIsDerived = image != nil && isDerived
		guard let id else { return }
		widgetPictures[id] = image
		if image != nil, isDerived {
			derivedWidgetPhotoIDs.insert(id)
		} else {
			derivedWidgetPhotoIDs.remove(id)
		}
	}

	/// The widget picture last framed or derived from the photo with `id` in this session, and whether it was derived.
	func widgetPicture(of id: UUID) -> (image: PersonImage, isDerived: Bool)? {
		widgetPictures[id].map { ($0, derivedWidgetPhotoIDs.contains(id)) }
	}

	/// Drops the widget picture kept for the photo with `id`, as when the photo it was derived from is framed anew.
	mutating func forgetWidgetPicture(of id: UUID) {
		widgetPictures[id] = nil
		derivedWidgetPhotoIDs.remove(id)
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

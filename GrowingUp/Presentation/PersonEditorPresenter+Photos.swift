import Core
import UIKit

/// The person's photos in the editing session: a timeline of up to `Constants.photosPerPersonLimit` photos, each dated as
/// closely as anyone knows, one of them selected for framing. The latest dated photo, else the undated one added last,
/// is primary: it stands for the person today, and the widget picture is framed from it, following it to a new photo.
///
/// The single-photo methods, `setMainPhoto(_:)`, `reframeMainPhoto(_:)` and `removeMainPhoto()`, act on the selected
/// photo, as they acted on the one photo before timelines.
extension PersonEditorPresenter {
	/// Every photo, the selected one with its current pictures.
	var photos: [PersonPhotoDraft] { timeline.photos }

	/// The photos in timeline order: dated ones from the earliest, then undated ones as they were added.
	var orderedPhotos: [PersonPhotoDraft] { timeline.ordered(birthday: birthDay, today: photoToday, calendar: calendar) }

	var primaryPhoto: PersonPhotoDraft? { timeline.primary(birthday: birthDay, today: photoToday, calendar: calendar) }

	var primaryPhotoID: UUID? { primaryPhoto?.id }

	/// The photo being framed.
	var selectedPhotoID: UUID? { selectedPhoto?.id }

	var selectedPhoto: PersonPhotoDraft? { timeline.selected }

	var canAddPhoto: Bool { photos.count < Constants.photosPerPersonLimit }

	/// Today: the day the session started on, or a later one once midnight passed while it stayed open, so a photo taken
	/// after midnight is not one from the future. No photo may be dated later.
	var photoToday: CalendarDay {
		max(CalendarDay(date: maximumBirthday, calendar: calendar), CalendarDay.today(now: clock(), calendar: calendar))
	}

	/// The edited day of birth, which dates a photo taken at an age.
	var birthDay: CalendarDay { CalendarDay(date: birthday, calendar: calendar) }

	// MARK: - Timeline

	/// Adds a newly picked photo from `source`, dated by the capture day it records when that is no later than today, and
	/// selects it. A photo that becomes primary gives the widget its picture. Its original moves to a staged file soon
	/// after, so it leaves memory once another photo is framed.
	func addPhoto(_ framed: FramedPhoto, from source: ImageCaptureSource) {
		guard canAddPhoto else { return }
		let draft = newDraft(of: framed)
		timeline.add(draft)
		syncWidgetPicture(picked: (draft.id, framed))
		analytics.track(.photoPicked(source: source))
		if let original = draft.originalImage { stage(original, pixels: framed.source) }
	}

	/// Writes the new original `image` to the session's staged folder, then lets the timeline drop its pixels; one that
	/// fails to write simply stays in memory, as every original did before.
	private func stage(_ image: PersonImage, pixels: UIImage) {
		let store = stagedOriginals
		Task { [weak self] in
			do {
				let url = try await store.stage(pixels, id: image.id)
				self?.timeline.stageOriginal(image.id, at: url)
			} catch {
				Logging.logError(CoreError(error: error))
			}
		}
	}

	/// Decodes a stored or staged original at its full size.
	private func loadOriginalPixels(_ image: PersonImage) async throws -> UIImage {
		if let staged = image.stagedOriginalURL { return try await ImagesCache.loadFullSize(at: staged) }
		return try await loadOriginal(image)
	}

	/// Selects the photo with `id` for framing.
	func selectPhoto(_ id: UUID) {
		guard photos.contains(where: { $0.id == id }) else { return }
		timeline.select(id)
	}

	/// Dates the photo with `id`; the primary photo, and the widget picture with it, may move to another photo.
	func updatePhotoDate(id: UUID, precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?, source: PhotoDateSource) {
		timeline.update(id) { draft in
			draft.precision = precision
			draft.takenDay = precision == .day || precision == .month || precision == .year ? takenDay : nil
			draft.ageYears = precision == .age ? ageYears : nil
			draft.source = precision == .none ? .unspecified : source
		}
		syncWidgetPicture()
	}

	/// Removes the photo with `id`; the selection moves to the new primary photo, which the widget picture follows.
	func removePhoto(id: UUID) {
		timeline.remove(id, birthday: birthDay, today: photoToday, calendar: calendar)
		syncWidgetPicture()
		analytics.track(.photoRemoved)
	}

	/// Replaces the selected photo's main picture with a new framing of `framingSource`. A widget picture derived from the
	/// primary photo in this session follows a new framing of it; one framed separately, or saved earlier, stays as it
	/// is, its region of the original unchanged.
	func reframeSelectedPhoto(_ framed: FramedPhoto) {
		keepMainPictureAsOriginal()
		appImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		if widgetPictureIsDerived, selectedPhotoID == primaryPhotoID { deriveWidgetPicture(from: framed) }
	}

	/// Replaces the main picture of the photo with `id`, selected or not, with a new framing of its source; false when the
	/// photo is gone, as when it was removed while the framing rendered.
	@discardableResult
	func reframePhoto(id: UUID, framed: FramedPhoto) -> Bool {
		guard photos.contains(where: { $0.id == id }) else { return false }
		guard id != selectedPhotoID else {
			reframeSelectedPhoto(framed)
			return true
		}
		timeline.update(id) { draft in
			if draft.originalImage == nil { draft.originalImage = PersonImage(id: draft.appImage.id, uiImage: draft.appImage.uiImage) }
			draft.appImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		}
		if widgetPictureIsDerived, id == primaryPhotoID { deriveWidgetPicture(from: framed) }
		return true
	}

	/// Gives the widget its picture from a stored or staged photo that became primary, once its original has loaded.
	///
	/// A picture that does not load leaves the widget picture as it was while its photo is still on the timeline; once
	/// that photo is gone, the widget picture goes too, as it would show a photo the person removed.
	func deriveWidgetPictureForPrimaryIfNeeded() async {
		guard let primary = primaryPhoto, primary.id != timeline.widgetPhotoID else { return }
		let source = primary.originalImage ?? primary.appImage
		var loaded = source.uiImage
		if loaded == nil {
			do {
				loaded = try await loadOriginalPixels(source)
			} catch is CancellationError {
				return
			} catch {
				Logging.logError(CoreError(error: error))
			}
		}
		guard primaryPhotoID == primary.id, timeline.widgetPhotoID != primary.id else { return }
		guard let image = loaded else {
			if let widgetPhotoID = timeline.widgetPhotoID, !photos.contains(where: { $0.id == widgetPhotoID }) {
				widgetImage = nil
				timeline.widgetPhotoID = nil
				timeline.widgetIsDerived = false
			}
			return
		}
		let crop = primary.originalImage == nil ? PhotoCrop.whole : primary.appImage.crop ?? .whole
		deriveWidgetPicture(from: FramedPhoto(source: image, crop: crop, picture: image))
		timeline.widgetPhotoID = primary.id
	}

	/// The region of the primary photo's framing source the widget's circle opens on: the circle's own while it was framed
	/// from that photo, else the centred square of the photo's main picture, which a new circle would be.
	func widgetCropStart(photoSize: CGSize) -> PhotoCrop? {
		guard let primary = primaryPhoto else { return nil }
		if timeline.widgetPhotoID == primary.id, let crop = widgetImage?.crop { return crop }
		let main = primary.originalImage == nil ? PhotoCrop.whole : primary.appImage.crop ?? .whole
		return WidgetPictureDeriver.crop(centredIn: main, ofPhotoSized: photoSize)
	}

	/// The primary photo's framing source at full size, which the widget's circle is framed from whichever photo is
	/// selected; nil without one or on failure.
	func loadPrimaryFramingSource() async -> UIImage? {
		guard let primary = primaryPhoto, primary.id != selectedPhotoID else { return await loadFramingSource() }
		let source = primary.originalImage ?? primary.appImage
		if let image = source.uiImage { return image }
		do {
			return try await loadOriginalPixels(source)
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			analytics.report(AnalyticsFailure(operation: "load_photo", error: error))
		}
		return nil
	}

	// MARK: - Single photo

	/// The photo both pictures are framed from: the original kept since it was picked, else, for a photo picked before
	/// originals were kept, the main picture itself, whose discarded pixels are gone. Nil without a main picture.
	var framingSource: PersonImage? {
		guard let appImage else { return nil }
		return originalImage ?? appImage
	}

	/// The region of `framingSource` the main picture shows: all of it when the main picture is its own original.
	var mainCrop: PhotoCrop? {
		guard let appImage else { return nil }
		guard let originalImage, originalImage.id != appImage.id else { return .whole }
		return appImage.crop
	}

	/// Replaces the selected photo, or adds one without it, with a newly picked one kept whole as the original, and
	/// derives the widget picture from the main picture's centred square when it is primary.
	func setMainPhoto(_ framed: FramedPhoto) {
		let draft = newDraft(of: framed)
		timeline.replaceSelected(with: draft)
		syncWidgetPicture(picked: (draft.id, framed))
	}

	/// Replaces the selected photo's main picture with a new framing; see `reframeSelectedPhoto(_:)`.
	func reframeMainPhoto(_ framed: FramedPhoto) {
		reframeSelectedPhoto(framed)
	}

	/// Removes the selected photo together with the pictures framed from it; without any photo left, the widget picture
	/// goes too, even one shown alone.
	func removeMainPhoto() {
		if let selected = selectedPhoto {
			removePhoto(id: selected.id)
		} else {
			analytics.track(.photoRemoved)
		}
		guard photos.isEmpty else { return }
		widgetImage = nil
		timeline.widgetPhotoID = nil
		timeline.widgetIsDerived = false
	}

	/// Replaces only the widget picture with a new framing of the primary photo's `framingSource`.
	func setWidgetPhoto(_ framed: FramedPhoto) {
		if let primary = primaryPhoto, primary.id != selectedPhotoID {
			// The circle's region belongs to the primary photo's original, which a photo picked before originals were kept
			// becomes now.
			timeline.update(primary.id) { draft in
				if draft.originalImage == nil { draft.originalImage = PersonImage(id: draft.appImage.id, uiImage: draft.appImage.uiImage) }
			}
		} else {
			keepMainPictureAsOriginal()
		}
		widgetImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		timeline.widgetPhotoID = primaryPhotoID
		timeline.widgetIsDerived = false
	}

	/// The photo both pictures are framed from at its full size, loaded from storage when it was saved earlier; `nil`
	/// without a main picture or on failure.
	func loadFramingSource() async -> UIImage? {
		guard let source = framingSource else { return nil }
		if let image = source.uiImage { return image }
		do {
			let loaded = try await loadOriginalPixels(source)
			// The photo may have been replaced or removed while loading; a stale image must not be framed.
			return framingSource?.id == source.id ? loaded : nil
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			analytics.report(AnalyticsFailure(operation: "load_photo", error: error))
		}
		return nil
	}

	/// The widget picture the person's page shows while there is no main photo, as `PersonPictureCandidates` picks it;
	/// `nil` without one or when it does not load, which the page answers silently with the monogram.
	func loadWidgetPicture() async -> UIImage? {
		guard let widgetImage else { return nil }
		if let image = widgetImage.uiImage { return image }
		let loaded = try? await loadImage(widgetImage)
		// The picture may have been replaced or removed while loading.
		return self.widgetImage?.id == widgetImage.id ? loaded : nil
	}

	// MARK: - Pictures

	/// A newly picked photo: kept whole as the original, dated by the day it was taken unless that is later than today,
	/// and added after every photo so far, so an undated one becomes the latest. A day the photo itself records is kept
	/// as its capture day, to restore later; the day a photo was just taken with the camera is a day set by hand.
	private func newDraft(of framed: FramedPhoto) -> PersonPhotoDraft {
		let taken = framed.takenDay.flatMap { $0 <= photoToday ? $0 : nil }
		let source: PhotoDateSource = taken == nil ? .unspecified : framed.dateSource == .exif ? .exif : .manual
		let latest = photos.map(\.addedAt).max().map { $0.addingTimeInterval(1) } ?? maximumBirthday
		return PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(uiImage: framed.picture, crop: framed.crop), originalImage: PersonImage(uiImage: framed.source),
			precision: taken == nil ? .none : .day, takenDay: taken, source: source, exifDay: source == .exif ? taken : nil,
			addedAt: max(maximumBirthday, latest))
	}

	/// Moves the widget picture to the primary photo when another photo became primary: at once from `picked` or a photo
	/// held in memory, else once a stored one has loaded; see `deriveWidgetPictureForPrimaryIfNeeded()`. Without any
	/// photo, the widget picture goes.
	private func syncWidgetPicture(picked: (id: UUID, framed: FramedPhoto)? = nil) {
		let primary = primaryPhoto
		guard primary?.id != timeline.widgetPhotoID else { return }
		guard let primary else {
			widgetImage = nil
			timeline.widgetPhotoID = nil
			timeline.widgetIsDerived = false
			return
		}
		guard let framed = picked?.id == primary.id ? picked?.framed : framedInMemory(primary) else { return }
		deriveWidgetPicture(from: framed)
		timeline.widgetPhotoID = primary.id
	}

	/// `draft` as a framing of its source, when its pictures are still in memory.
	private func framedInMemory(_ draft: PersonPhotoDraft) -> FramedPhoto? {
		if let original = draft.originalImage {
			guard let source = original.uiImage else { return nil }
			return FramedPhoto(source: source, crop: draft.appImage.crop ?? .whole, picture: draft.appImage.uiImage ?? source)
		}
		return draft.appImage.uiImage.map { FramedPhoto(source: $0, crop: .whole, picture: $0) }
	}

	/// A main picture saved before originals were kept becomes the original the first time a picture is framed from it,
	/// so it stays stored, whole, once the main picture is replaced; framing never crops a framed picture again.
	private func keepMainPictureAsOriginal() {
		guard originalImage == nil, let appImage else { return }
		originalImage = PersonImage(id: appImage.id, uiImage: appImage.uiImage)
	}

	/// Renders the widget picture from the original: the centred square of the main picture's region.
	private func deriveWidgetPicture(from framed: FramedPhoto) {
		let crop = WidgetPictureDeriver.crop(centredIn: framed.crop, ofPhotoSized: CropGeometry.pixelSize(of: framed.source))
		let picture = framed.source.cropped(to: crop).downsized(maxPixelSide: WidgetPictureDeriver.maxPixelSide)
		widgetImage = PersonImage(uiImage: picture, crop: crop)
		timeline.widgetIsDerived = true
	}
}

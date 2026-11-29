import Core
import UIKit

/// The person's photos in the editing session: a timeline of up to `Constants.photosPerPersonLimit` photos, each dated as
/// closely as anyone knows, one of them selected for framing. The latest one is primary: it stands for the person today
/// and on the widget.
extension PersonEditorPresenter {
	/// Every photo, the selected one with its current pictures.
	var photos: [PersonPhotoDraft] { timeline.photos }

	var orderedPhotos: [PersonPhotoDraft] { timeline.ordered(birthday: birthDay, calendar: calendar) }

	var primaryPhoto: PersonPhotoDraft? { timeline.primary(birthday: birthDay, calendar: calendar) }

	var primaryPhotoID: UUID? { primaryPhoto?.id }

	/// The photo being framed.
	var selectedPhotoID: UUID? { selectedPhoto?.id }

	var selectedPhoto: PersonPhotoDraft? { timeline.selected }

	var canAddPhoto: Bool { photos.count < Constants.photosPerPersonLimit }

	/// The latest day a photo can be dated on: the day the session started.
	var photoToday: CalendarDay { CalendarDay(date: maximumBirthday, calendar: calendar) }

	/// The edited day of birth, which dates a photo taken at an age.
	var birthDay: CalendarDay { CalendarDay(date: birthday, calendar: calendar) }

	/// The oldest age a photo can be dated at: the person's age today.
	var maximumPhotoAge: Int {
		max(0, calendar.dateComponents([.year], from: birthday, to: photoToday.endOfDay(in: calendar)).year ?? 0)
	}

	// MARK: - Timeline

	/// Adds a newly picked photo from `source`, dated by the capture day it records, and selects it. Its original moves to
	/// a staged file soon after, so it leaves memory once another photo is framed.
	func addPhoto(_ framed: FramedPhoto, from source: ImageCaptureSource) {
		guard canAddPhoto else { return }
		let draft = newDraft(of: framed)
		timeline.add(draft)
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

	/// Selects the photo with `id` for framing.
	func selectPhoto(_ id: UUID) {
		guard photos.contains(where: { $0.id == id }) else { return }
		timeline.select(id)
	}

	/// Dates the photo with `id`, which may make another photo primary; a day matching the capture day the photo records
	/// keeps that as its source.
	func setPhotoDate(id: UUID, precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?) {
		timeline.update(id) { draft in
			draft.precision = precision
			draft.takenDay = takenDay
			draft.ageYears = ageYears
			draft.source =
				switch precision {
				case .none: .unspecified
				case .day where takenDay != nil && takenDay == draft.exifDay: .exif
				default: .manual
				}
		}
	}

	/// Removes the photo with `id`; the selection moves to the new primary photo.
	func removePhoto(id: UUID) {
		timeline.remove(id, birthday: birthDay, calendar: calendar)
		analytics.track(.photoRemoved)
	}

	/// Replaces the main picture of the photo with `id`, selected or not, with a new framing of its source; false when the
	/// photo is gone, as when it was removed while the framing rendered.
	@discardableResult
	func reframePhoto(id: UUID, framed: FramedPhoto) -> Bool {
		guard photos.contains(where: { $0.id == id }) else { return false }
		timeline.update(id) { draft in
			draft.keepAppImageAsOriginal()
			draft.appImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		}
		return true
	}

	/// The region of the primary photo's framing source the widget's circle opens on: the circle's own while it was framed
	/// from that photo, else the centred square of the photo's main picture, which a new circle would be.
	func widgetCropStart(photoSize: CGSize) -> PhotoCrop? {
		guard let primary = primaryPhoto else { return nil }
		if widgetPhotoID == primary.id, let crop = widgetImage?.crop { return crop }
		let main = primary.originalImage == nil ? PhotoCrop.whole : primary.appImage.crop ?? .whole
		return WidgetPictureDeriver.crop(centredIn: main, ofPhotoSized: photoSize)
	}

	/// The primary photo's framing source at full size, which the widget's circle is framed from whichever photo is
	/// selected; nil without one or on failure.
	func loadPrimaryFramingSource() async -> UIImage? {
		guard let primary = primaryPhoto, primary.id != selectedPhotoID else { return await loadFramingSource() }
		return await loadFullSize(primary.originalImage ?? primary.appImage)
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
		widgetPhotoID = nil
	}

	/// Replaces only the widget picture with a new framing of the primary photo's `framingSource`.
	func setWidgetPhoto(_ framed: FramedPhoto) {
		if let primary = primaryPhoto {
			// The circle's region belongs to the primary photo's original, which a photo picked before originals were kept
			// becomes now.
			timeline.update(primary.id) { $0.keepAppImageAsOriginal() }
		}
		widgetImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		widgetPhotoID = primaryPhotoID
	}

	/// The photo both pictures are framed from at its full size, loaded from storage when it was saved earlier; `nil`
	/// without a main picture or on failure.
	func loadFramingSource() async -> UIImage? {
		guard let source = framingSource else { return nil }
		let loaded = await loadFullSize(source)
		// The photo may have been replaced or removed while loading; a stale image must not be framed.
		return framingSource?.id == source.id ? loaded : nil
	}

	/// `source` at its full size, decoded from its staged file or the store unless it is in memory; nil on failure.
	private func loadFullSize(_ source: PersonImage) async -> UIImage? {
		if let image = source.uiImage { return image }
		do {
			if let staged = source.stagedOriginalURL { return try await ImagesCache.loadFullSize(at: staged) }
			return try await loadOriginal(source)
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

	/// A newly picked photo: kept whole as the original, dated by the day it was taken, and added after every photo so
	/// far. A day the photo itself records is kept as its capture day, to restore later; the day a photo was just taken
	/// with the camera is a day set by hand.
	private func newDraft(of framed: FramedPhoto) -> PersonPhotoDraft {
		let taken = framed.takenDay
		let source: PhotoDateSource = taken == nil ? .unspecified : framed.dateSource == .exif ? .exif : .manual
		let latest = photos.map(\.addedAt).max().map { $0.addingTimeInterval(1) } ?? maximumBirthday
		return PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(uiImage: framed.picture, crop: framed.crop), originalImage: PersonImage(uiImage: framed.source),
			precision: taken == nil ? .none : .day, takenDay: taken, source: source, exifDay: source == .exif ? taken : nil,
			addedAt: max(maximumBirthday, latest))
	}
}

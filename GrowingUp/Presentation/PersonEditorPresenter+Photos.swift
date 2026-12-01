import Core
import UIKit

extension PersonEditorPresenter {
	var photos: [PersonPhotoDraft] { timeline.photos }

	var orderedPhotos: [PersonPhotoDraft] { timeline.ordered(birthday: birthDay, calendar: calendar) }

	var primaryPhoto: PersonPhotoDraft? { timeline.primary(birthday: birthDay, calendar: calendar) }

	var primaryPhotoID: UUID? { primaryPhoto?.id }

	var selectedPhotoID: UUID? { selectedPhoto?.id }

	var selectedPhoto: PersonPhotoDraft? { timeline.selected }

	var canAddPhoto: Bool { photoSlotsLeft > 0 }

	var photoSlotsLeft: Int { max(0, Constants.photosPerPersonLimit - photos.count) }

	var photoToday: CalendarDay { CalendarDay(date: maximumBirthday, calendar: calendar) }

	var birthDay: CalendarDay { CalendarDay(date: birthday, calendar: calendar) }

	var maximumPhotoAge: Int {
		max(0, calendar.dateComponents([.year], from: birthday, to: photoToday.endOfDay(in: calendar)).year ?? 0)
	}

	func addPhoto(_ framed: FramedPhoto, from source: ImageCaptureSource) {
		guard canAddPhoto else { return }
		let draft = newDraft(of: framed)
		timeline.append(draft)
		timeline.select(draft.id)
		analytics.track(.photoPicked(source: source))
		guard let original = draft.originalImage else { return }
		let store = stagedOriginals
		Task { [weak self] in
			do {
				let url = try await store.stage(framed.source, id: original.id)
				self?.timeline.stageOriginal(original.id, at: url)
			} catch {
				Logging.logError(CoreError(error: error))
			}
		}
	}

	/// Adds one photo of a batch import without showing it, its original already written to disk rather than kept in
	/// memory, so a batch holds one decoded original at a time. Nil when the person has no room left, the original
	/// can't be written, or the import was stopped meanwhile.
	func importPhoto(_ framed: FramedPhoto) async -> UUID? {
		guard canAddPhoto, !Task.isCancelled else { return nil }
		var draft = newDraft(of: framed)
		guard let original = draft.originalImage else { return nil }
		let url: URL
		do {
			url = try await stagedOriginals.stage(framed.source, id: original.id)
		} catch {
			Logging.logError(CoreError(error: error))
			return nil
		}
		guard !Task.isCancelled else {
			try? FileManager.default.removeItem(at: url)
			return nil
		}
		draft.originalImage = PersonImage(id: original.id, stagedOriginalURL: url)
		timeline.append(draft)
		return draft.id
	}

	func selectPhoto(_ id: UUID) {
		guard photos.contains(where: { $0.id == id }) else { return }
		timeline.select(id)
	}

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

	func removePhoto(id: UUID) {
		timeline.remove(id, birthday: birthDay, calendar: calendar)
		analytics.track(.photoRemoved)
		guard photos.isEmpty else { return }
		widgetImage = nil
		widgetPhotoID = nil
	}

	@discardableResult
	func reframePhoto(id: UUID, framed: FramedPhoto) -> Bool {
		guard let reframed = photos.first(where: { $0.id == id }) else { return false }
		// A widget picture that is just this photo's portrait follows its new framing.
		if widgetImage?.id == reframed.appImage.id { widgetPhotoID = nil }
		timeline.update(id) { draft in
			draft.keepAppImageAsOriginal()
			draft.appImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
		}
		return true
	}

	func widgetCropStart(photoSize: CGSize) -> PhotoCrop? {
		guard let primary = primaryPhoto else { return nil }
		if widgetPhotoID == primary.id, let crop = widgetImage?.crop { return crop }
		let main = primary.originalImage == nil ? PhotoCrop.whole : primary.appImage.crop ?? .whole
		return WidgetPictureDeriver.crop(centredIn: main, ofPhotoSized: photoSize)
	}

	func loadPrimaryFramingSource() async -> UIImage? {
		guard let primary = primaryPhoto, primary.id != selectedPhotoID else { return await loadFramingSource() }
		return await loadFullSize(primary.originalImage ?? primary.appImage)
	}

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

	func removeMainPhoto() {
		if let selected = selectedPhoto {
			removePhoto(id: selected.id)
		} else {
			analytics.track(.photoRemoved)
			widgetImage = nil
			widgetPhotoID = nil
		}
	}

	func setWidgetPhoto(_ framed: FramedPhoto) {
		if let primary = primaryPhoto {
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

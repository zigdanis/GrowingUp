import Foundation

/// A person's photo while it is edited: its pictures, what they are framed from, and its date with where that came from.
public struct PersonPhotoDraft: Equatable, Sendable, Identifiable {
	public var id: UUID
	public var appImage: PersonImage
	public var originalImage: PersonImage?
	public private(set) var precision: PhotoDatePrecision
	public private(set) var takenDay: CalendarDay?
	public private(set) var ageYears: Int?
	/// Where the date came from; setting `date` keeps it right.
	public private(set) var source: PhotoDateSource
	/// The day the photo file records; nil when it records none.
	public let exifDay: CalendarDay?
	public var addedAt: Date

	public init(
		id: UUID,
		appImage: PersonImage,
		originalImage: PersonImage? = nil,
		precision: PhotoDatePrecision = .none,
		takenDay: CalendarDay? = nil,
		ageYears: Int? = nil,
		source: PhotoDateSource = .unspecified,
		exifDay: CalendarDay? = nil,
		addedAt: Date
	) {
		self.id = id
		self.appImage = appImage
		self.originalImage = originalImage
		self.precision = precision
		self.takenDay = takenDay
		self.ageYears = ageYears
		self.source = source
		self.exifDay = exifDay
		self.addedAt = addedAt
	}

	public init(_ photo: PersonPhoto) {
		self.init(
			id: photo.id, appImage: PersonImage(id: photo.appPicId, crop: photo.appPicCrop),
			originalImage: photo.originalPicId.map { PersonImage(id: $0) }, precision: photo.precision, takenDay: photo.takenDay,
			ageYears: photo.ageYears, source: photo.source, exifDay: photo.exifDay, addedAt: photo.addedAt)
	}

	public var photo: PersonPhoto {
		PersonPhoto(
			id: id, appPicId: appImage.id, originalPicId: originalImage?.id, appPicCrop: appImage.crop, precision: precision,
			takenDay: takenDay, ageYears: ageYears, source: source, exifDay: exifDay, addedAt: addedAt)
	}

	/// When the photo was taken. A date set to the very day the file records counts as recorded again, and any other as
	/// given by hand.
	public var date: PhotoDate {
		get { PhotoDate(precision: precision, takenDay: takenDay, ageYears: ageYears) }
		set {
			precision = newValue.precision
			takenDay = newValue.takenDay
			ageYears = newValue.ageYears
			let isRecorded = exifDay.map(newValue.isDay) ?? false
			source = !newValue.isDated ? .unspecified : isRecorded ? .exif : .manual
		}
	}

	public var isDated: Bool { date.isDated }

	/// The photo its pictures are framed from: the original kept since it was picked, else, for a photo picked before
	/// originals were kept, the main picture itself, whose discarded pixels are gone.
	public var framingSource: PersonImage { originalImage ?? appImage }

	/// The region of `framingSource` the main picture shows: all of it when the main picture is its own original; nil for
	/// a photo without an original, whose region was never stored.
	public var savedCrop: PhotoCrop? {
		guard let originalImage else { return nil }
		return originalImage.id == appImage.id ? .whole : appImage.crop
	}

	public mutating func keepAppImageAsOriginal() {
		guard originalImage == nil else { return }
		originalImage = PersonImage(id: appImage.id, uiImage: appImage.uiImage)
	}
}

import Foundation

/// A photo of a person's timeline as the editor saves it: its pictures, which may be new and held in memory or already
/// stored, and when it was taken. It saves as a `PersonPhoto`.
public struct PersonPhotoDraft: Equatable, Sendable, Identifiable {
	public var id: UUID
	/// The portrait picture, with the region of the original it shows as its `crop`.
	public var appImage: PersonImage
	public var originalImage: PersonImage?
	public var precision: PhotoDatePrecision
	public var takenDay: CalendarDay?
	public var ageYears: Int?
	public var source: PhotoDateSource
	public var exifDay: CalendarDay?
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

	/// A stored photo, kept as it is: its pictures by identifier, with nothing new to write.
	public init(_ photo: PersonPhoto) {
		self.init(
			id: photo.id, appImage: PersonImage(id: photo.appPicId, crop: photo.appPicCrop),
			originalImage: photo.originalPicId.map { PersonImage(id: $0, uiImage: nil) }, precision: photo.precision, takenDay: photo.takenDay,
			ageYears: photo.ageYears, source: photo.source, exifDay: photo.exifDay, addedAt: photo.addedAt)
	}

	/// The photo as the store keeps it.
	public var photo: PersonPhoto {
		PersonPhoto(
			id: id, appPicId: appImage.id, originalPicId: originalImage?.id, appPicCrop: appImage.crop, precision: precision,
			takenDay: takenDay, ageYears: ageYears, source: source, exifDay: exifDay, addedAt: addedAt)
	}

	public var isDated: Bool { precision != .none }

	/// A portrait picture saved before originals were kept becomes the original the first time a picture is framed from
	/// it, so it stays stored, whole, once the portrait picture is replaced.
	public mutating func keepAppImageAsOriginal() {
		guard originalImage == nil else { return }
		originalImage = PersonImage(id: appImage.id, uiImage: appImage.uiImage)
	}
}

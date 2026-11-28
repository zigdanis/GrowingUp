import Foundation

/// One photo of a person's timeline as a backup keeps it, its pictures by identifier; see `PersonPhoto`.
public struct BackupPersonPhoto: Codable, Equatable, Sendable {
	public var id: UUID
	public var appPicId: UUID
	public var originalPicId: UUID?
	public var appPicCrop: PhotoCrop?
	public var precision: PhotoDatePrecision
	/// `yyyy-MM-dd`.
	public var takenDay: CalendarDay?
	public var ageYears: Int?
	public var source: PhotoDateSource
	/// `yyyy-MM-dd`.
	public var exifDay: CalendarDay?
	public var addedAt: Date

	public init(_ photo: PersonPhoto) {
		id = photo.id
		appPicId = photo.appPicId
		originalPicId = photo.originalPicId
		appPicCrop = photo.appPicCrop
		precision = photo.precision
		takenDay = photo.takenDay
		ageYears = photo.ageYears
		source = photo.source
		exifDay = photo.exifDay
		addedAt = photo.addedAt
	}

	/// The photo with its pictures under the identifiers `pictures` gives them; nil when its portrait picture has none.
	public func photo(renaming pictures: [UUID: UUID]) -> PersonPhoto? {
		guard let appPicId = pictures[appPicId] else { return nil }
		let originalPicId = self.originalPicId.flatMap { pictures[$0] }
		return PersonPhoto(
			id: id, appPicId: appPicId, originalPicId: originalPicId,
			appPicCrop: self.originalPicId != nil && originalPicId == nil ? nil : appPicCrop, precision: precision, takenDay: takenDay,
			ageYears: ageYears, source: source, exifDay: exifDay, addedAt: addedAt)
	}

	/// Whether the date makes sense for its precision: a day for a day, a month or a year, a whole number of years for
	/// an age.
	public var hasConsistentDate: Bool {
		switch precision {
		case .day, .month, .year: return takenDay != nil && ageYears == nil
		case .age: return (ageYears ?? -1) >= 0 && takenDay == nil
		case .none: return takenDay == nil && ageYears == nil
		}
	}

	/// The pictures the photo refers to: the portrait picture and its original, when there is one.
	public var pictureIds: [UUID] {
		[appPicId] + (originalPicId.map { [$0] } ?? [])
	}
}

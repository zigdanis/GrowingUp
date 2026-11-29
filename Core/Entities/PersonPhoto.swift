import Foundation

public struct PersonPhoto: Codable, Equatable, Hashable, Sendable, Identifiable {
	public var id: UUID
	public var appPicId: UUID
	public var originalPicId: UUID?
	public var appPicCrop: PhotoCrop?
	public var precision: PhotoDatePrecision
	public var takenDay: CalendarDay?
	public var ageYears: Int?
	public var source: PhotoDateSource
	public var exifDay: CalendarDay?
	public var addedAt: Date

	public init(
		id: UUID,
		appPicId: UUID,
		originalPicId: UUID? = nil,
		appPicCrop: PhotoCrop? = nil,
		precision: PhotoDatePrecision = .none,
		takenDay: CalendarDay? = nil,
		ageYears: Int? = nil,
		source: PhotoDateSource = .unspecified,
		exifDay: CalendarDay? = nil,
		addedAt: Date
	) {
		self.id = id
		self.appPicId = appPicId
		self.originalPicId = originalPicId
		self.appPicCrop = appPicCrop
		self.precision = precision
		self.takenDay = takenDay
		self.ageYears = ageYears
		self.source = source
		self.exifDay = exifDay
		self.addedAt = addedAt
	}

	public func anchorDay(birthday: CalendarDay) -> CalendarDay? {
		switch precision {
		case .day:
			return takenDay
		case .month:
			return takenDay.map { taken in
				taken.year == birthday.year && taken.month == birthday.month ? birthday : CalendarDay(year: taken.year, month: taken.month, day: 1)
			}
		case .year:
			return takenDay.map { taken in taken.year == birthday.year ? birthday : CalendarDay(year: taken.year, month: 1, day: 1) }
		case .age:
			return ageYears.map { birthday.adding(years: $0) }
		case .none:
			return nil
		}
	}

	public func effectiveDay(birthday: CalendarDay, calendar: Calendar = .current) -> CalendarDay {
		anchorDay(birthday: birthday) ?? CalendarDay(date: addedAt, calendar: calendar)
	}
}

extension PersonPhoto {
	public var pictureIds: [UUID] {
		[appPicId, originalPicId].compactMap { $0 }
	}

	public func renamingPictures(_ rename: (UUID) -> UUID?) -> PersonPhoto? {
		guard let renamedAppPicId = rename(appPicId) else { return nil }
		var photo = self
		photo.appPicId = renamedAppPicId
		photo.originalPicId = originalPicId.flatMap(rename)
		if originalPicId != nil && photo.originalPicId == nil { photo.appPicCrop = nil }
		return photo
	}
}

extension PersonPhoto {
	public static func timeline(of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current) -> [PersonPhoto] {
		photos.map { (photo: $0, day: $0.effectiveDay(birthday: birthday, calendar: calendar)) }
			.sorted { ($0.day, $0.photo.addedAt, $0.photo.id.uuidString) < ($1.day, $1.photo.addedAt, $1.photo.id.uuidString) }
			.map(\.photo)
	}

	public static func primary(of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current) -> PersonPhoto? {
		timeline(of: photos, birthday: birthday, calendar: calendar).last
	}

	public static func photo(
		on day: CalendarDay, of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current
	) -> PersonPhoto? {
		let ordered = timeline(of: photos, birthday: birthday, calendar: calendar)
		return ordered.last { $0.effectiveDay(birthday: birthday, calendar: calendar) <= day } ?? ordered.first
	}

	public static func kept(_ photos: [PersonPhoto]) -> [PersonPhoto] {
		var seen = Set<UUID>()
		return Array(photos.filter { seen.insert($0.id).inserted }.prefix(Constants.photosPerPersonLimit))
	}
}

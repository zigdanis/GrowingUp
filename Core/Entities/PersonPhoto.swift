import Foundation

/// One photo on a person's timeline: the portrait picture the app shows, the original it is framed from, and when it was
/// taken, as closely as anyone knows.
public struct PersonPhoto: Codable, Equatable, Hashable, Sendable, Identifiable {
	public var id: UUID
	/// The portrait picture, in the image store.
	public var appPicId: UUID
	/// The photo as it was picked; nil for a photo picked before originals were kept.
	public var originalPicId: UUID?
	/// The region of the original the portrait picture shows; nil without an original.
	public var appPicCrop: PhotoCrop?
	public var precision: PhotoDatePrecision
	/// The day for `.day`, a day of the month for `.month` and of the year for `.year`; nil for `.age` and `.none`.
	public var takenDay: CalendarDay?
	/// The whole years the person was for `.age`, so the photo moves with an edited birthday; nil otherwise.
	public var ageYears: Int?
	public var source: PhotoDateSource
	/// The capture day the photo itself records, kept after the date is edited so it can be restored.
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

	/// The day the photo's date starts on; nil for an undated photo. A month or a year starts on its first day, or on
	/// `birthday` when the person was born in it; an age on the birthday that reaches it.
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

	/// The day the photo ranks by on the timeline: its anchor day, or for an undated photo the day it was added.
	public func effectiveDay(birthday: CalendarDay, calendar: Calendar = .current) -> CalendarDay {
		anchorDay(birthday: birthday) ?? CalendarDay(date: addedAt, calendar: calendar)
	}
}

// MARK: - Pictures

extension PersonPhoto {
	/// The pictures the photo refers to: the portrait picture and its original, when there is one.
	public var pictureIds: [UUID] {
		[appPicId] + (originalPicId.map { [$0] } ?? [])
	}

	/// The photo with its pictures under the identifiers `rename` gives them; nil when its portrait picture gets none. A
	/// framing that refers to an original that gets none goes with it.
	public func renamingPictures(_ rename: (UUID) -> UUID?) -> PersonPhoto? {
		guard let renamedAppPicId = rename(appPicId) else { return nil }
		var photo = self
		photo.appPicId = renamedAppPicId
		photo.originalPicId = originalPicId.flatMap(rename)
		if originalPicId != nil && photo.originalPicId == nil { photo.appPicCrop = nil }
		return photo
	}
}

// MARK: - Timeline

extension PersonPhoto {
	/// `photos` from the earliest by effective day, then by when they were added.
	public static func timeline(of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current) -> [PersonPhoto] {
		photos.map { (photo: $0, day: $0.effectiveDay(birthday: birthday, calendar: calendar)) }
			.sorted { ($0.day, $0.photo.addedAt, $0.photo.id.uuidString) < ($1.day, $1.photo.addedAt, $1.photo.id.uuidString) }
			.map(\.photo)
	}

	/// The photo that stands for the person today and on the widget: the latest on the timeline.
	public static func primary(of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current) -> PersonPhoto? {
		timeline(of: photos, birthday: birthday, calendar: calendar).last
	}

	/// The photo that shows the person on `day`: the latest taken by then, else the earliest.
	public static func photo(
		on day: CalendarDay, of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar = .current
	) -> PersonPhoto? {
		let ordered = timeline(of: photos, birthday: birthday, calendar: calendar)
		return ordered.last { $0.effectiveDay(birthday: birthday, calendar: calendar) <= day } ?? ordered.first
	}

	/// `photos` as a person keeps them: each identity once, at most `Constants.photosPerPersonLimit`.
	public static func kept(_ photos: [PersonPhoto]) -> [PersonPhoto] {
		var seen = Set<UUID>()
		return Array(photos.filter { seen.insert($0.id).inserted }.prefix(Constants.photosPerPersonLimit))
	}
}

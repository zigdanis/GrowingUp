import Foundation

/// One photo on a person's timeline: the portrait picture the app shows, the original it is framed from, and when it was
/// taken, as closely as anyone knows.
public struct PersonPhoto: Equatable, Hashable, Sendable, Identifiable {
	/// The photo's own identity on the timeline, apart from its pictures, which framing it again replaces.
	public var id: UUID
	/// The portrait picture, in the image store.
	public var appPicId: UUID
	/// The photo as it was picked, in the image store; nil for a photo picked before originals were kept.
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

	/// The one photo of a person saved before photos had a timeline: undated, identified by its picture, and added when
	/// the person was.
	public static func legacy(appPicId: UUID, originalPicId: UUID?, appPicCrop: PhotoCrop?, addedAt: Date) -> PersonPhoto {
		PersonPhoto(id: appPicId, appPicId: appPicId, originalPicId: originalPicId, appPicCrop: appPicCrop, addedAt: addedAt)
	}

	public var isDated: Bool { precision != .none }

	/// The day the photo takes its place on the timeline from, never later than `today`; nil for an undated photo.
	///
	/// A month or a year starts on its first day, or on `birthday` when the person was born in it; an age starts on the
	/// birthday that reaches it, so it moves when the birthday is edited.
	public func anchorDay(birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> CalendarDay? {
		let anchor: CalendarDay?
		switch precision {
		case .day:
			anchor = takenDay
		case .month:
			anchor = takenDay.map { taken in
				let start = CalendarDay(year: taken.year, month: taken.month, day: 1)
				return start.year == birthday.year && start.month == birthday.month ? max(start, birthday) : start
			}
		case .year:
			anchor = takenDay.map { taken in
				let start = CalendarDay(year: taken.year, month: 1, day: 1)
				return start.year == birthday.year ? max(start, birthday) : start
			}
		case .age:
			anchor = ageYears.map { birthday.adding(months: max($0, 0) * 12, calendar: calendar) }
		case .none:
			anchor = nil
		}
		return anchor.map { min($0, today) }
	}
}

// MARK: - Timeline order

extension PersonPhoto {
	/// A photo with the day it shows from.
	private typealias Anchored = (photo: PersonPhoto, day: CalendarDay)

	/// `photos` in the order a timeline shows them: dated photos from the earliest, by `anchorDay` and then by when they
	/// were added, followed by undated photos in the order they were added.
	public static func timeline(
		of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current
	) -> [PersonPhoto] {
		let (dated, undated) = chronology(of: photos, birthday: birthday, today: today, calendar: calendar)
		return dated.map(\.photo) + undated
	}

	/// The photo that stands for the person today, on their page and their widget: the latest dated photo, so an undated
	/// one never takes the place of a dated one; without any, the undated photo added last.
	public static func primary(
		of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current
	) -> PersonPhoto? {
		let (dated, undated) = chronology(of: photos, birthday: birthday, today: today, calendar: calendar)
		return dated.last?.photo ?? undated.last
	}

	/// The photo that shows the person on `referenceDay`: nobody before `birthday`; the primary photo from `today` on;
	/// otherwise the latest dated photo taken by then. Before the first dated photo, an undated photo stands in, or
	/// without one the earliest dated photo, so a child already born never loses their face.
	public static func photo(
		on referenceDay: CalendarDay, of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay,
		calendar: Calendar = .current
	) -> PersonPhoto? {
		guard referenceDay >= birthday, !photos.isEmpty else { return nil }
		let (dated, undated) = chronology(of: photos, birthday: birthday, today: today, calendar: calendar)
		guard referenceDay < today else { return dated.last?.photo ?? undated.last }
		if let taken = dated.last(where: { $0.day <= referenceDay }) { return taken.photo }
		return undated.last ?? dated.first?.photo
	}

	/// The dated photos in timeline order with their days, and the undated ones in the order they were added. A photo
	/// whose precision lacks the value it needs counts as undated.
	private static func chronology(
		of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay, calendar: Calendar
	) -> (dated: [Anchored], undated: [PersonPhoto]) {
		var dated: [Anchored] = []
		var undated: [PersonPhoto] = []
		for photo in photos {
			if let day = photo.anchorDay(birthday: birthday, today: today, calendar: calendar) {
				dated.append((photo, day))
			} else {
				undated.append(photo)
			}
		}
		dated.sort { ($0.day, $0.photo.addedAt, $0.photo.id.uuidString) < ($1.day, $1.photo.addedAt, $1.photo.id.uuidString) }
		undated.sort { ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString) }
		return (dated, undated)
	}
}

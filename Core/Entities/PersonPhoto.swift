import Foundation

/// One photo on a person's timeline: the portrait picture the app shows, the original it is framed from, and when it was
/// taken, as closely as anyone knows.
public struct PersonPhoto: Equatable, Hashable, Sendable, Identifiable {
	/// The oldest age in whole years a photo can be dated at; anything beyond it is no real age, and the stores and
	/// backups refuse it.
	public static let maximumAgeYears = 200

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

	/// The one photo of a person saved before photos had a timeline: undated, identified by its picture, added when the
	/// person was, and from `.legacy`, so it keeps standing for them today; see `primary(of:birthday:today:calendar:)`.
	public static func legacy(appPicId: UUID, originalPicId: UUID?, appPicCrop: PhotoCrop?, addedAt: Date) -> PersonPhoto {
		PersonPhoto(
			id: appPicId, appPicId: appPicId, originalPicId: originalPicId, appPicCrop: appPicCrop, source: .legacy, addedAt: addedAt)
	}

	public var isDated: Bool { precision != .none }

	/// Whether the date makes sense for its precision: a real day for a day, a month or a year, a whole number of years
	/// up to `maximumAgeYears` for an age, and nothing for an undated photo. A capture day, kept with any precision, must
	/// be a real day too, so neither can be a day the calendar lacks, such as February 30.
	public var hasConsistentDate: Bool {
		guard exifDay?.isValid ?? true, takenDay?.isValid ?? true else { return false }
		switch precision {
		case .day, .month, .year: return takenDay != nil && ageYears == nil
		case .age: return ageYears.map { (0...Self.maximumAgeYears).contains($0) } == true && takenDay == nil
		case .none: return takenDay == nil && ageYears == nil
		}
	}

	/// The day the photo takes its place on the timeline from, never later than `today`; nil for an undated photo. See
	/// `unclampedAnchorDay(birthday:calendar:)`.
	public func anchorDay(birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> CalendarDay? {
		unclampedAnchorDay(birthday: birthday, calendar: calendar).map { min($0, today) }
	}

	/// The day the photo takes its place on the timeline from, even when it is later than today, as a capture day taken
	/// east of here can be; nil for an undated photo.
	///
	/// A month or a year starts on its first day, or on `birthday` when the person was born in it; an age starts on the
	/// birthday that reaches it, as `calendar` counts years, so it moves when the birthday is edited and agrees with the
	/// age the app shows on every calendar; see `CalendarDay.adding(years:calendar:)`.
	public func unclampedAnchorDay(birthday: CalendarDay, calendar: Calendar = .current) -> CalendarDay? {
		switch precision {
		case .day:
			return takenDay
		case .month:
			return takenDay.map { taken in
				let start = CalendarDay(year: taken.year, month: taken.month, day: 1)
				return start.year == birthday.year && start.month == birthday.month ? max(start, birthday) : start
			}
		case .year:
			return takenDay.map { taken in
				let start = CalendarDay(year: taken.year, month: 1, day: 1)
				return start.year == birthday.year ? max(start, birthday) : start
			}
		case .age:
			return ageYears.map { birthday.adding(years: min(max($0, 0), Self.maximumAgeYears), calendar: calendar) }
		case .none:
			return nil
		}
	}

	/// Whether the photo is dated by a month, a year or an age that starts after `today`, a date nobody can know yet, as
	/// an age the person has not reached. A photo dated to the day never is: a capture day taken east of here can be
	/// ahead of today here.
	public func hasApproximateDateAhead(of today: CalendarDay, birthday: CalendarDay, calendar: Calendar = .current) -> Bool {
		guard precision != .day, let day = unclampedAnchorDay(birthday: birthday, calendar: calendar) else { return false }
		return day > today
	}
}

// MARK: - Timeline order

extension PersonPhoto {
	/// A photo with the day it ranks by on the timeline; see `chronology(of:birthday:calendar:)`.
	private typealias Anchored = (photo: PersonPhoto, day: CalendarDay)

	/// `photos` in the order a timeline shows them: dated photos from the earliest, by the day they rank by and then by
	/// when they were added, followed by undated photos in the order they were added.
	///
	/// Every dated photo ranks by `unclampedAnchorDay(birthday:calendar:)`, the day it was taken or starts from, even one
	/// ahead of today, as a capture day taken east of here can be. The order is therefore the same on every day: `today`
	/// is accepted for symmetry with the other methods and does not change it; see
	/// `chronology(of:birthday:calendar:)`.
	public static func timeline(
		of photos: [PersonPhoto], birthday: CalendarDay, today _: CalendarDay, calendar: Calendar = .current
	) -> [PersonPhoto] {
		let (dated, undated) = chronology(of: photos, birthday: birthday, calendar: calendar)
		return dated.map(\.photo) + undated
	}

	/// The photo that stands for the person today, on their page and their widget: the latest dated photo, so an undated
	/// one never takes the place of a dated one; without any, the undated photo added last.
	///
	/// The `.legacy` photo, the one a person already had before photos were dated, already stands for them today: it
	/// counts as taken today, when it was added, so a photo dated earlier, such as a baby photo added later, never
	/// replaces it or its widget picture, while one dated today and added after it does.
	///
	/// Apart from the `.legacy` photo, the answer is the same on every day: dated photos rank by the day they were taken
	/// or start from, even one ahead of today, so midnight never hands the place of the latest photo, or the widget's, to
	/// another one. The editor and the stores keep a month, a year or an age from lying ahead of today; see
	/// `AddPersonParameters.savedTimeline(replacing:storedBirthday:now:calendar:)`.
	public static func primary(
		of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current
	) -> PersonPhoto? {
		let (dated, undated) = chronology(of: photos, birthday: birthday, calendar: calendar)
		return primary(dated: dated, undated: undated, today: today)
	}

	/// `photos` as a save on `today` keeps them: once another photo stands for the person, the `.legacy` photo it took
	/// over from becomes an ordinary undated one, so the newer photo stays primary on every later day, when the legacy
	/// photo would otherwise count as taken on that day and reclaim its place.
	public static func settlingLegacy(
		_ photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay, calendar: Calendar = .current
	) -> [PersonPhoto] {
		settlingLegacy(photos, primary: primary(of: photos, birthday: birthday, today: today, calendar: calendar))
	}

	/// `photos` with every `.legacy` photo an ordinary undated one once `primary`, another photo, stands for the person.
	public static func settlingLegacy(_ photos: [PersonPhoto], primary: PersonPhoto?) -> [PersonPhoto] {
		guard let primary, primary.source != .legacy else { return photos }
		return photos.map { photo in
			guard photo.source == .legacy else { return photo }
			var settled = photo
			settled.source = .unspecified
			return settled
		}
	}

	private static func primary(dated: [Anchored], undated: [PersonPhoto], today: CalendarDay) -> PersonPhoto? {
		let current = dated + undated.filter { $0.source == .legacy }.map { (photo: $0, day: today) }
		return current.max(by: precedes)?.photo ?? undated.last
	}

	/// The photo that shows the person on `referenceDay`: nobody before `birthday`; the primary photo from `today` on;
	/// otherwise the latest dated photo taken by then. Before the first dated photo, an undated photo stands in, or
	/// without one the earliest dated photo, so a child already born never loses their face.
	public static func photo(
		on referenceDay: CalendarDay, of photos: [PersonPhoto], birthday: CalendarDay, today: CalendarDay,
		calendar: Calendar = .current
	) -> PersonPhoto? {
		guard referenceDay >= birthday, !photos.isEmpty else { return nil }
		let (dated, undated) = chronology(of: photos, birthday: birthday, calendar: calendar)
		guard referenceDay < today else { return primary(dated: dated, undated: undated, today: today) }
		// Before today, a photo taken by `referenceDay` is one that shows from it.
		if let taken = dated.last(where: { $0.day <= referenceDay }) { return taken.photo }
		return undated.last ?? dated.first?.photo
	}

	/// The dated photos in timeline order with the days they rank by, and the undated ones in the order they were added.
	/// A photo whose precision lacks the value it needs counts as undated.
	///
	/// Every dated photo ranks by `unclampedAnchorDay(birthday:calendar:)`, never by a day clamped to today: a day that
	/// moved with the clock would carry a photo ahead of today past the others one midnight after another, and the app's
	/// mosaic and the person's page, which read the timeline anew each day, would stop showing the photo whose picture the
	/// widget keeps in the stored `widgetPicId`, saved on the day it was chosen.
	private static func chronology(
		of photos: [PersonPhoto], birthday: CalendarDay, calendar: Calendar
	) -> (dated: [Anchored], undated: [PersonPhoto]) {
		var dated: [Anchored] = []
		var undated: [PersonPhoto] = []
		for photo in photos {
			if let day = photo.unclampedAnchorDay(birthday: birthday, calendar: calendar) {
				dated.append((photo, day))
			} else {
				undated.append(photo)
			}
		}
		dated.sort(by: precedes)
		undated.sort { ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString) }
		return (dated, undated)
	}

	/// Timeline order of dated photos: by the day they rank by, then by when they were added.
	private static func precedes(_ lhs: Anchored, _ rhs: Anchored) -> Bool {
		(lhs.day, lhs.photo.addedAt, lhs.photo.id.uuidString) < (rhs.day, rhs.photo.addedAt, rhs.photo.id.uuidString)
	}
}

//
//  AddPersonParameters.swift
//  GrowingUp
//
//  Created by zigdanis on 20/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

public struct AddPersonParameters: Equatable, Sendable {
	public var name: String
	public var dayOfBirth: Date
	public var timeOfBirth: Date
	public var appImage: PersonImage?
	public var widgetImage: PersonImage?
	/// The photo as it was picked, which both pictures are framed from through their `crop`; see `Person.originalPicId`.
	public var originalImage: PersonImage?
	public var isOnWidget: Bool
	public var celebratesBirthdays: Bool
	/// The whole photo timeline, when the editor saves one; `appImage`, `originalImage` and their crop are then taken
	/// from its primary photo. Nil saves the single photo of `appImage` in place of the primary one and keeps the others;
	/// see `timelineDrafts(replacing:now:calendar:)`.
	public var photos: [PersonPhotoDraft]?

	public init(
		name: String,
		dayOfBirth: Date,
		timeOfBirth: Date,
		appImage: PersonImage?,
		widgetImage: PersonImage?,
		isOnWidget: Bool,
		celebratesBirthdays: Bool = true,
		originalImage: PersonImage? = nil,
		photos: [PersonPhotoDraft]? = nil
	) {
		self.name = name
		self.dayOfBirth = dayOfBirth
		self.timeOfBirth = timeOfBirth
		self.appImage = appImage
		self.widgetImage = widgetImage
		self.isOnWidget = isOnWidget
		self.celebratesBirthdays = celebratesBirthdays
		self.originalImage = originalImage
		self.photos = photos
	}
}

public extension AddPersonParameters {

	/// The day of `dayOfBirth` and the time of `timeOfBirth` as `calendar` counts them, with the era, which the year of a
	/// calendar such as the Japanese one needs to name a single year: without it, Heisei 2, 1990, would read as Reiwa 2,
	/// 2020. A leap month, as the Chinese calendar has, is kept too: without it, March 22, 2023, the first day of the leap
	/// second month, would read as the first day of the ordinary second month, February 20.
	func dateComponents(in calendar: Calendar = .current) -> DateComponents {
		var components = DateComponents()
		let yearMonthDay = calendar.dateComponents([.era, .year, .month, .day], from: dayOfBirth)
		let hourMinuteSecond = calendar.dateComponents([.hour, .minute, .second], from: timeOfBirth)
		components.setValue(yearMonthDay.era, for: .era)
		components.isLeapMonth = yearMonthDay.isLeapMonth
		components.setValue(yearMonthDay.year, for: .year)
		components.setValue(yearMonthDay.month, for: .month)
		components.setValue(yearMonthDay.day, for: .day)
		components.setValue(hourMinuteSecond.hour, for: .hour)
		components.setValue(hourMinuteSecond.minute, for: .minute)
		components.setValue(hourMinuteSecond.second, for: .second)
		return components
	}

	/// The birthday as the store keeps it: the day of `dayOfBirth` at the time of `timeOfBirth`, in whole seconds.
	///
	/// One instant for both, as the editor sends and a birthday left alone keeps, is that instant itself: taking it apart
	/// and putting it back together could move it, as to the first of the two hours a clock repeats when daylight saving
	/// time ends.
	func combinedDate(in calendar: Calendar = .current) -> Date {
		guard dayOfBirth != timeOfBirth else {
			return Date(timeIntervalSinceReferenceDate: floor(dayOfBirth.timeIntervalSinceReferenceDate))
		}
		let components = dateComponents(in: calendar)
		guard let combined = calendar.date(from: components) else {
			Logging.logError(CoreError.failedToCreateDate)
			return Date()
		}
		return combined
	}

	/// The photo timeline these parameters save over `current`, the photos stored so far: `photos` when given.
	///
	/// Without them, `appImage` and `originalImage` are a single photo in place of the primary one, the others staying as
	/// they are: a framing of the primary photo again keeps its date, a new photo starts undated, and no `appImage`
	/// removes the primary photo.
	func timelineDrafts(replacing current: [PersonPhoto], now: Date = Date(), calendar: Calendar = .current) -> [PersonPhotoDraft] {
		if let photos { return photos }
		let primary = PersonPhoto.primary(
			of: current, birthday: CalendarDay(date: combinedDate(in: calendar), calendar: calendar), today: .today(now: now, calendar: calendar),
			calendar: calendar)
		let others = current.filter { $0.id != primary?.id }.map(PersonPhotoDraft.init)
		guard let appImage else { return others }
		guard let primary, frames(primary) else {
			return others + [PersonPhotoDraft(id: appImage.id, appImage: appImage, originalImage: originalImage, addedAt: now)]
		}
		var reframed = PersonPhotoDraft(primary)
		reframed.appImage = appImage
		reframed.originalImage = originalImage
		return others + [reframed]
	}

	/// The timeline these parameters save over `current`, the photos stored so far with a person born at
	/// `storedBirthday`, as the stores keep it: `timelineDrafts(replacing:now:calendar:)` with each photo once, the first
	/// of an identity kept. Beyond `Constants.photosPerPersonLimit` photos it throws `CoreError.photosLimitReached`, and
	/// for a date that makes no sense `CoreError.invalidPhotoDate`, so nothing is written: one inconsistent with its
	/// precision, such as an age beyond `PersonPhoto.maximumAgeYears`, or a month, a year or an age that starts after
	/// today, such as an age the person has not reached; see `PersonPhoto.hasApproximateDateAhead(of:birthday:calendar:)`.
	///
	/// A photo `current` holds with the same date saves as it is even ahead of today: today moved back since it was dated,
	/// as after a flight west. An age, which moves with the birthday, does only when the person was saved born on the same
	/// day, as on the birthday that reached it; a month or a year, which does not, whatever the birthday now is.
	func savedTimeline(
		replacing current: [PersonPhoto], storedBirthday: Date? = nil, now: Date = Date(), calendar: Calendar = .current
	) throws -> [PersonPhotoDraft] {
		var seen = Set<UUID>()
		let timeline = timelineDrafts(replacing: current, now: now, calendar: calendar).filter { seen.insert($0.id).inserted }
		guard timeline.count <= Constants.photosPerPersonLimit else { throw CoreError.photosLimitReached }
		guard timeline.allSatisfy(\.photo.hasConsistentDate) else { throw CoreError.invalidPhotoDate }
		let birthday = CalendarDay(date: combinedDate(in: calendar), calendar: calendar)
		let today = CalendarDay.today(now: now, calendar: calendar)
		let isSameBirthday = storedBirthday.map { CalendarDay(date: $0, calendar: calendar) == birthday } ?? false
		let stored = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		for draft in timeline where draft.photo.hasApproximateDateAhead(of: today, birthday: birthday, calendar: calendar) {
			let keptUnchanged = stored[draft.id].map {
				$0.precision == draft.precision && $0.takenDay == draft.takenDay && $0.ageYears == draft.ageYears
			}
			let allowedWhileAhead = keptUnchanged == true && (draft.precision == .age ? isSameBirthday : storedBirthday != nil)
			guard allowedWhileAhead else { throw CoreError.invalidPhotoDate }
		}
		return timeline
	}

	/// Whether saving these parameters over `person`, as the editor last saw them, changes their photos: the timeline, or
	/// for a save without one the main picture with its original and region, and the widget picture with its region and
	/// the photo given as the main picture either way. Throws like `savedTimeline(replacing:storedBirthday:now:calendar:)`.
	func changesPhotos(of person: Person, now: Date = Date(), calendar: Calendar = .current) throws -> Bool {
		guard widgetImage?.id == person.widgetPicId, widgetImage?.crop == person.widgetPicCrop else { return true }
		// Another photo given as the main picture changes which one stands for the person.
		guard appImage?.id == person.appPicId else { return true }
		guard photos != nil else {
			return appImage?.id != person.appPicId || appImage?.crop != person.appPicCrop || originalImage?.id != person.originalPicId
		}
		let saved = try savedTimeline(replacing: person.photos, storedBirthday: person.birthday, now: now, calendar: calendar)
		return Set(saved.map(\.photo)) != Set(person.photos)
	}

	/// These parameters with the photos `person` has stored in place of their own: the timeline, the main picture with
	/// its original and region, and the widget picture with its region, all by identifier, so saving them writes no file.
	func keepingPhotos(of person: Person) -> AddPersonParameters {
		var kept = self
		kept.photos = person.photos.map(PersonPhotoDraft.init)
		kept.appImage = person.appPicId.map { PersonImage(id: $0, uiImage: nil, crop: person.appPicCrop) }
		kept.originalImage = person.originalPicId.map { PersonImage(id: $0, uiImage: nil) }
		kept.widgetImage = person.widgetPicId.map { PersonImage(id: $0, uiImage: nil, crop: person.widgetPicCrop) }
		return kept
	}

	/// Whether `appImage` and `originalImage` frame the same photo as `photo`: its picture as it was, or its original,
	/// or the picture of a photo picked before originals were kept, which serves as its original.
	private func frames(_ photo: PersonPhoto) -> Bool {
		guard let appImage else { return false }
		guard let originalImage else { return appImage.id == photo.appPicId }
		return appImage.id == photo.appPicId || originalImage.id == photo.appPicId || originalImage.id == photo.originalPicId
	}
}

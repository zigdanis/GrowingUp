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

	func dateComponents() -> DateComponents {
		var components = DateComponents()
		let yearMonthDay = Calendar.current.dateComponents([.year, .month, .day], from: dayOfBirth)
		let hourMinuteSecond = Calendar.current.dateComponents([.hour, .minute, .second], from: timeOfBirth)
		components.setValue(yearMonthDay.year, for: .year)
		components.setValue(yearMonthDay.month, for: .month)
		components.setValue(yearMonthDay.day, for: .day)
		components.setValue(hourMinuteSecond.hour, for: .hour)
		components.setValue(hourMinuteSecond.minute, for: .minute)
		components.setValue(hourMinuteSecond.second, for: .second)
		return components
	}

	func combinedDate() -> Date {
		let components = dateComponents()
		guard let combined = Calendar.current.date(from: components) else {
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
			of: current, birthday: CalendarDay(date: combinedDate(), calendar: calendar), today: .today(now: now, calendar: calendar),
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

	/// The timeline these parameters save over `current` as the stores keep it: `timelineDrafts(replacing:now:calendar:)`
	/// with each photo once, the first of an identity kept. Beyond `Constants.photosPerPersonLimit` photos it throws
	/// `CoreError.photosLimitReached`, and for a date that makes no sense for its precision, such as an age beyond
	/// `PersonPhoto.maximumAgeYears`, `CoreError.invalidPhotoDate`, so nothing is written.
	func savedTimeline(replacing current: [PersonPhoto], now: Date = Date(), calendar: Calendar = .current) throws -> [PersonPhotoDraft] {
		var seen = Set<UUID>()
		let timeline = timelineDrafts(replacing: current, now: now, calendar: calendar).filter { seen.insert($0.id).inserted }
		guard timeline.count <= Constants.photosPerPersonLimit else { throw CoreError.photosLimitReached }
		guard timeline.allSatisfy(\.photo.hasConsistentDate) else { throw CoreError.invalidPhotoDate }
		return timeline
	}

	/// Whether saving these parameters over `person`, as the editor last saw them, changes their photos: the timeline, or
	/// for a save without one the main picture with its original and region, and the widget picture with its region
	/// either way. Throws like `savedTimeline(replacing:now:calendar:)`.
	func changesPhotos(of person: Person) throws -> Bool {
		guard widgetImage?.id == person.widgetPicId, widgetImage?.crop == person.widgetPicCrop else { return true }
		guard photos != nil else {
			return appImage?.id != person.appPicId || appImage?.crop != person.appPicCrop || originalImage?.id != person.originalPicId
		}
		return Set(try savedTimeline(replacing: person.photos).map(\.photo)) != Set(person.photos)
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

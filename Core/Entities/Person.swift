//
//  Person.swift
//  GrowingUp
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

public struct Person: Equatable, Hashable, Sendable {

	public var id: UUID
	public var name: String
	public var birthday: Date
	/// The primary photo's portrait picture; see `primaryPhoto(today:calendar:)`.
	public var appPicId: UUID?
	public var widgetPicId: UUID?
	/// The photo as it was picked, which both pictures are framed from; nil for a photo picked before originals were
	/// kept, whose main picture serves as its own original.
	public var originalPicId: UUID?
	/// The region of the original the main picture shows; nil without an original.
	public var appPicCrop: PhotoCrop?
	/// The region of the original, or of a main picture serving as one, that the widget picture shows; nil when unknown.
	public var widgetPicCrop: PhotoCrop?
	public var isOnWidget: Bool
	public var createdDate: Date
	/// Whether the overview celebrates this person's birthday with confetti.
	public var celebratesBirthdays: Bool
	/// The person's place in the mosaic, set by reordering; people never reordered share 0 and follow `createdDate`.
	public var displayOrder: Int
	/// Every photo of the person's timeline, in no particular order; `appPicId`, `originalPicId` and `appPicCrop` are
	/// those of the primary one, which the widget shows.
	public var photos: [PersonPhoto]

	public init(
		id: UUID,
		name: String,
		birthday: Date,
		appPicId: UUID?,
		widgetPicId: UUID?,
		isOnWidget: Bool,
		createdDate: Date,
		celebratesBirthdays: Bool = true,
		displayOrder: Int = 0,
		originalPicId: UUID? = nil,
		appPicCrop: PhotoCrop? = nil,
		widgetPicCrop: PhotoCrop? = nil,
		photos: [PersonPhoto] = []
	) {
		self.id = id
		self.name = name
		self.birthday = birthday
		self.appPicId = appPicId
		self.widgetPicId = widgetPicId
		self.isOnWidget = isOnWidget
		self.createdDate = createdDate
		self.celebratesBirthdays = celebratesBirthdays
		self.displayOrder = displayOrder
		self.originalPicId = originalPicId
		self.appPicCrop = appPicCrop
		self.widgetPicCrop = widgetPicCrop
		self.photos = photos
	}

	/// Whether the person has a photo; a widget picture alone stands in for it on their page, so it counts as one.
	public var hasPhoto: Bool {
		appPicId != nil || widgetPicId != nil || !photos.isEmpty
	}

	/// The day of birth in the time zone of `calendar`.
	public func birthDay(in calendar: Calendar = .current) -> CalendarDay {
		CalendarDay(date: birthday, calendar: calendar)
	}

	/// The photos in the order the timeline shows them; see `PersonPhoto.timeline(of:birthday:today:calendar:)`.
	public func timelinePhotos(today: CalendarDay, calendar: Calendar = .current) -> [PersonPhoto] {
		PersonPhoto.timeline(of: photos, birthday: birthDay(in: calendar), today: today, calendar: calendar)
	}

	/// The photo that stands for the person today: the one whose portrait is `appPicId`, which a save or a restore stored
	/// together with the widget picture framed from it, so the app and the widget show the same photo even once the day
	/// of birth reads differently here, as after a flight across time zones. Without such a photo, as for a timeline
	/// nobody has saved yet, it is `PersonPhoto.primary(of:birthday:today:calendar:)`.
	public func primaryPhoto(today: CalendarDay, calendar: Calendar = .current) -> PersonPhoto? {
		storedPrimaryPhoto ?? PersonPhoto.primary(of: photos, birthday: birthDay(in: calendar), today: today, calendar: calendar)
	}

	/// The photo that shows the person on `referenceDay`: from today on the primary photo, see
	/// `primaryPhoto(today:calendar:)`, and before it `PersonPhoto.photo(on:of:birthday:today:calendar:)`.
	public func photo(for referenceDay: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> PersonPhoto? {
		let birthDay = birthDay(in: calendar)
		if referenceDay >= today, referenceDay >= birthDay, let storedPrimaryPhoto { return storedPrimaryPhoto }
		return PersonPhoto.photo(on: referenceDay, of: photos, birthday: birthDay, today: today, calendar: calendar)
	}

	/// The photo whose portrait is the stored `appPicId`; nil when no photo has it.
	private var storedPrimaryPhoto: PersonPhoto? {
		guard let appPicId else { return nil }
		return photos.first { $0.appPicId == appPicId }
	}

	public var dateComponents: DateComponents {
		return dateComponents(at: Date())
	}

	/// Age, broken into time components, computed from `birthday` up to `date`.
	/// Used by the widget to render age at each timeline entry's date.
	public func dateComponents(at date: Date) -> DateComponents {
		return AgeCalculator.ageComponents(from: birthday, to: date)
	}

	/// The start of the day of birth; the era and a leap month, as the Japanese and Chinese calendars have, are kept.
	public var dayOfBirth: Date {
		Calendar.current.startOfDay(for: birthday)
	}

	public var timeOfBirth: Date {
		let timeComponents = Calendar.current.dateComponents([.hour, .minute, .second], from: birthday)
		return Calendar.current.date(from: timeComponents) ?? Date()
	}

}

/// The mosaic order, shared by the viewer's pages and the widgets: by `displayOrder`, then by `createdDate`.
extension Person: Comparable {

	public static func < (lhs: Person, rhs: Person) -> Bool {
		(lhs.displayOrder, lhs.createdDate) < (rhs.displayOrder, rhs.createdDate)
	}
}

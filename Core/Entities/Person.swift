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
	/// The primary photo's portrait picture; see `PersonPhoto.primary(of:birthday:calendar:)`.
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
	/// those of the primary one.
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
		appPicId != nil || widgetPicId != nil
	}

	public func birthDay(in calendar: Calendar = .current) -> CalendarDay {
		CalendarDay(date: birthday, calendar: calendar)
	}

	/// The photo that shows the person on `day`: for nil, today, the stored primary photo, whose portrait is `appPicId`;
	/// on another day, see `PersonPhoto.photo(on:of:birthday:calendar:)`.
	public func photo(on day: CalendarDay?, calendar: Calendar = .current) -> PersonPhoto? {
		guard let day else { return photos.first { $0.appPicId == appPicId } }
		return PersonPhoto.photo(on: day, of: photos, birthday: birthDay(in: calendar), calendar: calendar)
	}

	public var dateComponents: DateComponents {
		return dateComponents(at: Date())
	}

	/// Age, broken into time components, computed from `birthday` up to `date`.
	/// Used by the widget to render age at each timeline entry's date.
	public func dateComponents(at date: Date) -> DateComponents {
		return AgeCalculator.ageComponents(from: birthday, to: date)
	}

	public var dayOfBirth: Date {
		let dayComponents = Calendar.current.dateComponents([.year, .month, .day], from: birthday)
		return Calendar.current.date(from: dayComponents) ?? Date()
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

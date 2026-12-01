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

	public func photo(on day: CalendarDay?, calendar: Calendar = .current) -> PersonPhoto? {
		guard let day else { return photo(withPicture: appPicId) }
		return PersonPhoto.photo(on: day, of: photos, birthday: birthDay(in: calendar), calendar: calendar)
	}

	public func photo(withPicture pictureID: UUID?) -> PersonPhoto? {
		pictureID.flatMap { id in photos.first { $0.appPicId == id } }
	}

	/// Whether the photo with this picture was taken after `day`. An undated photo counts as taken at birth, so it is
	/// from later only before birth.
	public func isPicture(_ pictureID: UUID?, takenAfter day: CalendarDay?, calendar: Calendar = .current) -> Bool {
		guard let day, let photo = photo(withPicture: pictureID) else { return false }
		let birth = birthDay(in: calendar)
		return day < (photo.anchorDay(birthday: birth) ?? birth)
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

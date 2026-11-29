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
	/// The whole photo timeline, as the editor saves it; nil saves `appImage` alone in place of the primary photo. See
	/// `timeline(replacing:now:)`.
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

	/// The timeline these parameters save over `current`, the photos stored so far: `photos` when given; otherwise
	/// `current` with `appImage` as a new undated photo in place of the primary one, or without it for no `appImage`.
	func timeline(replacing current: [PersonPhoto], now: Date = Date()) -> [PersonPhoto] {
		if let photos { return photos.map(\.photo) }
		let primary = PersonPhoto.primary(of: current, birthday: CalendarDay(date: combinedDate()))
		let others = current.filter { $0.id != primary?.id }
		guard let appImage else { return others }
		return others + [
			PersonPhoto(id: appImage.id, appPicId: appImage.id, originalPicId: originalImage?.id, appPicCrop: appImage.crop, addedAt: now)
		]
	}
}

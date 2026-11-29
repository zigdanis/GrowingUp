//
//  AddPersonParameters.swift
//  GrowingUpTests
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation
import UIKit

@testable import Core
@testable import GrowingUp

extension AddPersonParameters {
	/// Parameters that save `appImage`, framed from `originalImage`, as the person's only photo.
	init(
		name: String, dayOfBirth: Date, timeOfBirth: Date, appImage: PersonImage?, widgetImage: PersonImage?, isOnWidget: Bool,
		celebratesBirthdays: Bool = true, originalImage: PersonImage? = nil
	) {
		self.init(
			name: name, dayOfBirth: dayOfBirth, timeOfBirth: timeOfBirth, widgetImage: widgetImage, isOnWidget: isOnWidget,
			celebratesBirthdays: celebratesBirthdays, photos: [])
		self.appImage = appImage
		self.originalImage = originalImage
	}

	/// The only photo's portrait picture; setting another one saves it as a new photo in its place.
	var appImage: PersonImage? {
		get { photos.first?.appImage }
		set {
			photos =
				newValue.map {
					[PersonPhotoDraft(id: $0.id, appImage: $0, originalImage: originalImage, addedAt: photos.first?.addedAt ?? Date())]
				} ?? []
		}
	}

	var originalImage: PersonImage? {
		get { photos.first?.originalImage }
		set { if !photos.isEmpty { photos[0].originalImage = newValue } }
	}

	static func createParameters() -> AddPersonParameters {
		AddPersonParameters(
			name: "John Snow", dayOfBirth: Date(), timeOfBirth: Date(), appImage: PersonImage(), widgetImage: PersonImage(), isOnWidget: true)
	}
}

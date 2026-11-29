//
//  Person.swift
//  GrowingUpTests
//
//  Created by zigdanis on 15/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

@testable import Core
@testable import GrowingUp

extension Person {

	/// A person with one undated photo, as every person with a picture has once the store loads.
	static func createPerson() -> Person {
		let picture = UUID()
		return Person(
			id: UUID(), name: "name", birthday: Date(), appPicId: picture, widgetPicId: UUID(), isOnWidget: false,
			createdDate: Date(), photos: [PersonPhoto(id: picture, appPicId: picture, addedAt: Date())])
	}
}

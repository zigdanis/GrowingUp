import Core
import UIKit
import XCTest

@testable import GrowingUp

@MainActor
final class WidgetPictureDraftTests: XCTestCase {
	private let circle = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.3, height: 0.3)

	func testAStoredPictureStandsOnlyWhileItsPhotoIsPrimary() {
		let person = Person.createPerson()
		let draft = WidgetPictureDraft(person: person)
		let other = photo()
		XCTAssertEqual(draft.picture(primary: PersonPhotoDraft(person.photos[0]))?.id, person.widgetPicId)
		XCTAssertEqual(draft.picture(primary: other)?.id, other.appImage.id, "Another primary photo shows its portrait")
		XCTAssertNil(draft.picture(primary: other)?.crop)
		XCTAssertNil(draft.picture(primary: nil), "A circle of a removed photo never lands")
		XCTAssertEqual(draft.image?.id, person.widgetPicId)
	}

	func testAPictureWithoutAPhotoStandsUntilThereIsOne() {
		var draft = WidgetPictureDraft(person: nil)
		XCTAssertNil(draft.picture(primary: nil))
		draft.frame(framed(), from: nil)
		XCTAssertEqual(draft.picture(primary: nil), draft.image)
		let first = photo()
		XCTAssertEqual(draft.picture(primary: first)?.id, first.appImage.id)
	}

	func testFramingStartsFromItsOwnRegionOnlyForTheSamePhoto() {
		let size = CGSize(width: 400, height: 200)
		let primary = photo()
		var draft = WidgetPictureDraft(person: nil)
		let centred = PhotoCrop(minX: 0.25, minY: 0, width: 0.5, height: 1)
		XCTAssertEqual(draft.cropStart(primary: primary, photoSize: size), centred)
		draft.frame(framed(), from: primary.id)
		XCTAssertEqual(draft.cropStart(primary: primary, photoSize: size), circle)
		XCTAssertEqual(draft.cropStart(primary: photo(), photoSize: size), centred)
	}

	func testANewPortraitReplacesOnlyAPictureThatWasThePortrait() {
		let picture = UUID()
		let shared = Person(
			id: UUID(), name: "Mia", birthday: Date(), appPicId: picture, widgetPicId: picture, isOnWidget: false,
			createdDate: Date(), photos: [PersonPhoto(id: picture, appPicId: picture, addedAt: Date())])
		var primary = PersonPhotoDraft(shared.photos[0])
		var draft = WidgetPictureDraft(person: shared)
		draft.portraitWillChange(of: primary)
		primary.appImage = PersonImage(uiImage: UIImage())
		XCTAssertEqual(draft.picture(primary: primary)?.id, primary.appImage.id)

		draft.frame(framed(), from: primary.id)
		draft.portraitWillChange(of: primary)
		XCTAssertEqual(draft.picture(primary: primary)?.crop, circle, "A picture framed by hand stays")
	}

	func testClearingLeavesNoPictureAndNoPhoto() {
		let person = Person.createPerson()
		let primary = PersonPhotoDraft(person.photos[0])
		var draft = WidgetPictureDraft(person: person)
		draft.clear()
		XCTAssertNil(draft.image)
		XCTAssertNil(draft.picture(primary: nil))
		XCTAssertEqual(draft.picture(primary: primary)?.id, primary.appImage.id, "The photo's portrait takes over")
	}

	private func photo() -> PersonPhotoDraft {
		PersonPhotoDraft(PersonPhoto(id: UUID(), appPicId: UUID(), addedAt: Date()))
	}

	private func framed() -> FramedPhoto {
		FramedPhoto(source: UIImage(), crop: circle, picture: UIImage())
	}
}

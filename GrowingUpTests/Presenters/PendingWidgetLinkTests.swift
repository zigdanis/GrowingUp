import Core
import XCTest

@testable import GrowingUp

final class PendingWidgetLinkTests: XCTestCase {
	private let people = (1...4).map { place in
		Person(
			id: UUID(), name: "Person \(place)", birthday: Date(timeIntervalSince1970: 0), appPicId: nil, widgetPicId: nil,
			isOnWidget: place != 2, createdDate: Date(timeIntervalSince1970: TimeInterval(place)), displayOrder: 5 - place)
	}

	func testAPersonLinkOpensThatPersonOnlyWhileTheyAreThereAndOnce() {
		var link = PendingWidgetLink()
		link.hold(.person(people[1].id))
		XCTAssertEqual(link.takePerson(in: people), people[1].id)
		XCTAssertNil(link.takePerson(in: people))

		link.hold(.person(UUID()))
		XCTAssertNil(link.takePerson(in: people))
		XCTAssertNil(link.takePerson(in: people))
	}

	func testAPlaceCountsAmongPinnedPeopleInMosaicOrder() {
		var link = PendingWidgetLink()
		link.hold(.personIndex(0))
		XCTAssertEqual(link.takePerson(in: people), people[3].id)
		link.hold(.personIndex(2))
		XCTAssertEqual(link.takePerson(in: people), people[0].id)
		link.hold(.personIndex(3))
		XCTAssertNil(link.takePerson(in: people))
	}

	func testALaterPersonLinkReplacesAnEarlierOne() {
		var link = PendingWidgetLink()
		link.hold(.personIndex(0))
		link.hold(.person(people[1].id))
		XCTAssertEqual(link.takePerson(in: people), people[1].id)

		link.hold(.person(people[1].id))
		link.hold(.personIndex(0))
		XCTAssertEqual(link.takePerson(in: people), people[3].id)
	}

	func testTheAddPersonLinkIsHeldApartFromAPersonLink() {
		var link = PendingWidgetLink()
		link.hold(.person(people[0].id))
		link.hold(.addPerson)
		XCTAssertEqual(link.takePerson(in: people), people[0].id)
		XCTAssertTrue(link.takeAddPerson())
		XCTAssertFalse(link.takeAddPerson())
		XCTAssertNil(link.takePerson(in: people))
	}

	func testDroppingLetsGoOfEveryLink() {
		var link = PendingWidgetLink()
		link.hold(.addPerson)
		link.hold(.personIndex(0))
		link.drop()
		XCTAssertFalse(link.takeAddPerson())
		XCTAssertNil(link.takePerson(in: people))
	}
}

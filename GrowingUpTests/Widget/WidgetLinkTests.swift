import Core
import XCTest

final class WidgetLinkTests: XCTestCase {
	private let id = UUID(uuidString: "00000000-0000-0000-0000-000000000006")!

	func testLinksKeepTheFormatAlreadyInstalledWidgetsUse() {
		XCTAssertEqual(WidgetLink.person(id).url.absoluteString, "growingup-app://?personID=00000000-0000-0000-0000-000000000006")
		XCTAssertEqual(WidgetLink.personIndex(5).url.absoluteString, "growingup-app://?personIndex=5")
		XCTAssertEqual(WidgetLink.addPerson.url.absoluteString, "growingup-app://add-person")
	}

	func testEveryLinkReadsBackAsItself() {
		for link in [WidgetLink.person(id), .personIndex(0), .personIndex(5), .addPerson] {
			XCTAssertEqual(WidgetLink(url: link.url), link)
		}
	}

	func testPersonIDWinsOverPlaceAndAnInvalidIDDoesNotFallBack() {
		XCTAssertEqual(link("growingup-app://?personID=\(id.uuidString)&personIndex=1"), .person(id))
		XCTAssertNil(link("growingup-app://?personID=invalid&personIndex=1"))
		XCTAssertNil(link("growingup-app://?personID&personIndex=1"))
	}

	func testRejectsNegativeOrMissingPlaces() {
		XCTAssertNil(link("growingup-app://?personIndex=-1"))
		XCTAssertNil(link("growingup-app://?personIndex=two"))
		XCTAssertNil(link("growingup-app://"))
	}

	func testAddPersonHostIgnoresTheQuery() {
		XCTAssertEqual(link("growingup-app://add-person?personID=\(id.uuidString)"), .addPerson)
	}

	private func link(_ string: String) -> WidgetLink? {
		WidgetLink(url: URL(string: string)!)
	}
}

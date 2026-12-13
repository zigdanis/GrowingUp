import Core
import XCTest

@testable import GrowingUp

final class MosaicOrderTests: XCTestCase {
	private let people = (1...4).map { place in
		Person(
			id: UUID(), name: "Person \(place)", birthday: Date(timeIntervalSince1970: 0), appPicId: nil, widgetPicId: nil,
			isOnWidget: false, createdDate: Date(timeIntervalSince1970: TimeInterval(place)), displayOrder: place)
	}

	private var ids: [UUID] { people.map(\.id) }

	func testMovingClampsToTheMosaicAndSkipsMovesThatChangeNothing() {
		XCTAssertEqual(MosaicOrder.moving(ids[0], to: 2, in: people)?.map(\.id), [ids[1], ids[2], ids[0], ids[3]])
		XCTAssertEqual(MosaicOrder.moving(ids[3], to: -5, in: people)?.map(\.id), [ids[3], ids[0], ids[1], ids[2]])
		XCTAssertEqual(MosaicOrder.moving(ids[0], to: 99, in: people)?.map(\.id), [ids[1], ids[2], ids[3], ids[0]])
		XCTAssertNil(MosaicOrder.moving(ids[1], to: 1, in: people))
		XCTAssertNil(MosaicOrder.moving(UUID(), to: 0, in: people))
	}

	func testShiftingMovesPastALeavingTileThatKeepsItsPlace() {
		XCTAssertEqual(MosaicOrder.shifting(ids[0], by: 1, in: people, leavingID: ids[1])?.map(\.id), [ids[1], ids[2], ids[0], ids[3]])
		XCTAssertEqual(MosaicOrder.shifting(ids[3], by: -9, in: people, leavingID: nil)?.map(\.id), [ids[3], ids[0], ids[1], ids[2]])
		XCTAssertNil(MosaicOrder.shifting(ids[3], by: 1, in: people, leavingID: nil))
		XCTAssertNil(MosaicOrder.shifting(ids[1], by: 1, in: people, leavingID: ids[1]))
	}

	func testNumberingCountsFromOneAndSkipsTheLeavingTile() {
		let reversed = Array(people.reversed())
		let numbered = MosaicOrder.numbering(reversed, leavingID: ids[2])
		XCTAssertEqual(numbered.map(\.id), reversed.map(\.id))
		XCTAssertEqual(numbered.map(\.displayOrder), [1, 3, 2, 3])
	}

	func testRestoringPutsPeopleBackInTheLastStoredOrder() {
		var order = MosaicOrder(storedIn: people)
		order.noteStored(order: [ids[3], ids[2], ids[1], ids[0]])
		let shown = MosaicOrder.numbering(people, leavingID: nil)
		XCTAssertEqual(order.restoringStored(shown).map(\.id), [ids[3], ids[2], ids[1], ids[0]])
	}

	func testRestoringKeepsThePlaceOfPeopleItForgotOrNeverStored() {
		var order = MosaicOrder(storedIn: Array(people.prefix(3)))
		var saved = people[0]
		saved.displayOrder = 10
		order.noteStored(saved)
		order.forget(ids[1])
		var shown = people
		shown[1].displayOrder = 20
		let restored = order.restoringStored(shown)
		XCTAssertEqual(restored.map(\.id), [ids[2], ids[3], ids[0], ids[1]])
		XCTAssertEqual(restored.map(\.displayOrder), [3, 4, 10, 20])
	}
}

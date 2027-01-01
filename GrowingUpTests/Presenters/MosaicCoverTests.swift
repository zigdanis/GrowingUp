import XCTest
@testable import GrowingUp

final class MosaicCoverTests: XCTestCase {
	private let first = UUID()
	private let second = UUID()

	func test_onlyAnotherPageOfTheOpenViewerCountsAsATurn() {
		var cover = MosaicCover()
		XCTAssertFalse(cover.turn(to: first), "Nothing is open")
		cover.show(first)
		XCTAssertFalse(cover.turn(to: first), "The pager reports the page it opens on")
		XCTAssertTrue(cover.turn(to: second))
		XCTAssertEqual(cover.personID, second)
		cover.showNewPerson()
		XCTAssertFalse(cover.turn(to: first), "A new person has no pages")
	}

	func test_cancelledNewPersonStaysUntilTheCoverHasClosed() {
		var cover = MosaicCover()
		cover.show(first)
		cover.showNewPerson()
		XCTAssertNil(cover.personID)
		cover.close()
		XCTAssertTrue(cover.isAddingPerson)
		XCTAssertFalse(cover.finishClosing())
		XCTAssertFalse(cover.isAddingPerson)
	}

	func test_addedPersonClosesIntoTheirTile() {
		var cover = MosaicCover()
		cover.showNewPerson()
		cover.close(onAdded: first)
		XCTAssertFalse(cover.isOpen)
		XCTAssertFalse(cover.isAddingPerson)
		XCTAssertEqual(cover.personID, first)
		XCTAssertNil(cover.leavingID)
	}

	func test_removedPersonLeavesOnce() {
		var cover = MosaicCover()
		cover.show(first)
		cover.close(onRemoved: first)
		XCTAssertFalse(cover.isOpen)
		XCTAssertEqual(cover.personID, first)
		XCTAssertEqual(cover.leavingID, first)
		XCTAssertEqual(cover.takeLeaving(), first)
		XCTAssertNil(cover.personID)
		XCTAssertNil(cover.takeLeaving())
	}

	func test_leavingPersonKeepsAnotherShownPerson() {
		var cover = MosaicCover()
		cover.show(first)
		cover.close(onRemoved: first)
		cover.turn(to: second)
		XCTAssertEqual(cover.takeLeaving(), first)
		XCTAssertEqual(cover.personID, second)
	}

	func test_widgetPeopleWaitOnlyForAnOpenCover() {
		var cover = MosaicCover()
		XCTAssertFalse(cover.closeForWidgetPeople())
		XCTAssertFalse(cover.finishClosing())
		cover.show(first)
		XCTAssertTrue(cover.closeForWidgetPeople())
		XCTAssertFalse(cover.isOpen)
		XCTAssertTrue(cover.finishClosing())
		XCTAssertFalse(cover.finishClosing(), "The sheet opens once")
		cover.show(first)
		XCTAssertTrue(cover.closeForWidgetPeople())
		cover.cancelWidgetPeople()
		XCTAssertFalse(cover.finishClosing())
	}
}

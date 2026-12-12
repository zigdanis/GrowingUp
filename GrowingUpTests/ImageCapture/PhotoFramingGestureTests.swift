import SwiftUI
import XCTest

@testable import GrowingUp

final class PhotoFramingGestureTests: XCTestCase {
	/// A landscape photo on a phone: aspect-filling the screen, it reaches 250 points past each side and none above or
	/// below, and covers the frame from zoom 1 up.
	private let geometry = CropGeometry(
		pixelSize: CGSize(width: 400, height: 300), shape: .rectangle, container: CGSize(width: 300, height: 600),
		insets: EdgeInsets(), idiom: .phone)

	func testADragMovesFromWhereThePhotoRestsAndStaysAtRestWhereItEnds() {
		var gesture = PhotoFramingGesture()
		XCTAssertEqual(gesture.drag(by: CGSize(width: 100, height: 0), in: geometry), 0)
		XCTAssertTrue(gesture.isMoving)
		XCTAssertEqual(gesture.framing.offset, CGSize(width: 100, height: 0))
		XCTAssertEqual(gesture.resting, .identity, "Only the gesture's end moves where the photo rests")
		gesture.endDrag(in: geometry)
		XCTAssertFalse(gesture.isMoving)
		XCTAssertEqual(gesture.resting, PhotoFraming(scale: 1, offset: CGSize(width: 100, height: 0)))
		gesture.drag(by: CGSize(width: 50, height: 0), in: geometry)
		XCTAssertEqual(gesture.framing.offset.width, 150, "The next drag starts where the last one ended")
	}

	func testADragPastTheEdgeRubberBandsReportsHowFarAndSettlesAtTheEdge() {
		var gesture = PhotoFramingGesture()
		let overshoot = gesture.drag(by: CGSize(width: 400, height: 20), in: geometry)
		XCTAssertEqual(overshoot, 150)
		XCTAssertGreaterThan(gesture.framing.offset.width, 250)
		XCTAssertLessThan(gesture.framing.offset.width, 400, "The photo resists past the edge")
		gesture.endDrag(in: geometry)
		XCTAssertEqual(gesture.framing, PhotoFraming(scale: 1, offset: CGSize(width: 250, height: 0)))
		XCTAssertEqual(gesture.resting, gesture.framing)
	}

	func testAPinchBelowTheCoverResistsAndSettlesBackAtIt() {
		var gesture = PhotoFramingGesture()
		let overshoot = gesture.magnify(by: 0.5, in: geometry)
		XCTAssertEqual(overshoot, 0.5 * 800 / 2, accuracy: 0.001, "Half the size the edges lose, on the longer side")
		XCTAssertTrue(gesture.isMoving)
		XCTAssertGreaterThan(gesture.framing.scale, 0.5)
		XCTAssertLessThan(gesture.framing.scale, 1)
		gesture.endMagnify(in: geometry)
		XCTAssertEqual(gesture.framing, .identity)
		XCTAssertEqual(gesture.resting, .identity)
		XCTAssertFalse(gesture.isMoving)
	}

	func testAPinchZoomsFromWhereThePhotoRests() {
		var gesture = PhotoFramingGesture()
		gesture.rest(at: PhotoFraming(scale: 2, offset: .zero))
		XCTAssertEqual(gesture.magnify(by: 1.5, in: geometry), 0)
		XCTAssertEqual(gesture.framing.scale, 3)
		gesture.endMagnify(in: geometry)
		XCTAssertEqual(gesture.resting.scale, 3)
	}

	func testSettlingOnANewCanvasClampsWhereThePhotoRestsAndKeepsTheGestureGoing() {
		var gesture = PhotoFramingGesture()
		gesture.rest(at: PhotoFraming(scale: 1, offset: CGSize(width: 250, height: 0)))
		gesture.drag(by: CGSize(width: -10, height: 0), in: geometry)
		let narrower = CropGeometry(
			pixelSize: CGSize(width: 400, height: 300), shape: .rectangle, container: CGSize(width: 300, height: 400),
			insets: EdgeInsets(), idiom: .phone)
		gesture.settle(in: narrower)
		XCTAssertEqual(gesture.resting, narrower.clamp(PhotoFraming(scale: 1, offset: CGSize(width: 250, height: 0))))
		XCTAssertEqual(gesture.framing, gesture.resting)
		XCTAssertTrue(gesture.isMoving)
	}

	func testStoppingEndsTheGestureWhereThePhotoShows() {
		var gesture = PhotoFramingGesture()
		gesture.drag(by: CGSize(width: 40, height: 0), in: geometry)
		gesture.stop()
		XCTAssertFalse(gesture.isMoving)
		XCTAssertEqual(gesture.framing.offset.width, 40)
		XCTAssertEqual(gesture.resting, .identity)
	}
}

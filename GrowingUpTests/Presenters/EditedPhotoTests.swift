import Core
import SwiftUI
import XCTest

@testable import GrowingUp

@MainActor
final class EditedPhotoTests: XCTestCase {
	private let id = UUID()
	private let phone = CGSize(width: 300, height: 600)
	/// The photo's top left region, half as wide and half as tall as the phone shows of it at zoom 1, so shown at zoom 2.
	private let closeUp = PhotoCrop(minX: 0, minY: 0, width: 1.0 / 3, height: 0.5)

	func testAPhotoLoadedBeforeTheWindowIsKnownTakesItsSavedFramingOnceItIs() {
		var edited = EditedPhoto(idiom: .phone)
		edited.show(photo, id: id, savedCrop: closeUp)
		XCTAssertNil(edited.geometry(of: photo))
		XCTAssertEqual(edited.framing, .identity)
		layOut(&edited, on: phone)
		XCTAssertEqual(edited.framing.scale, 2, accuracy: 1e-6)
		XCTAssertEqual(edited.framing, edited.savedFraming)
		XCTAssertFalse(edited.isReframed(for: id))
	}

	func testAWindowResizedAroundAPhotoAtRestKeepsItOnItsSavedPicture() throws {
		var edited = shown()
		layOut(&edited, on: CGSize(width: 1000, height: 700))
		let geometry = try XCTUnwrap(edited.geometry(of: photo))
		XCTAssertEqual(edited.framing, geometry.framing(showing: closeUp))
		XCTAssertFalse(edited.isReframed(for: id))
	}

	func testAWindowResizedAroundAMovedPhotoKeepsItMoved() throws {
		var edited = shown()
		edited.drag(by: CGSize(width: -100, height: 0), selectedID: id)
		edited.endDrag(selectedID: id)
		let moved = edited.framing
		layOut(&edited, on: CGSize(width: 300, height: 400))
		let geometry = try XCTUnwrap(edited.geometry(of: photo))
		XCTAssertEqual(edited.framing, geometry.clamp(moved))
		XCTAssertEqual(edited.savedFraming, geometry.framing(showing: closeUp))
		XCTAssertTrue(edited.isReframed(for: id))
		edited.reset(selectedID: id)
		XCTAssertEqual(edited.framing, edited.savedFraming)
	}

	func testOnlyTheSelectedPhotoMoves() {
		var edited = shown()
		let other = UUID()
		let before = edited.framing
		edited.drag(by: CGSize(width: -40, height: 0), selectedID: other)
		edited.magnify(by: 1.5, selectedID: other)
		XCTAssertFalse(edited.isMoving)
		XCTAssertEqual(edited.framing, before)

		edited.drag(by: CGSize(width: -40, height: 0), selectedID: id)
		let dragged = edited.framing
		edited.endDrag(selectedID: other)
		XCTAssertFalse(edited.isMoving, "The drag ends even though its photo is gone")
		XCTAssertEqual(edited.framing, dragged)
		XCTAssertFalse(edited.isReframed(for: other))
		edited.reset(selectedID: other)
		XCTAssertEqual(edited.framing, dragged)
	}

	func testASavedFramingIsNoLongerAChangeUnlessThePhotoMovedMeanwhile() {
		var edited = shown()
		edited.drag(by: CGSize(width: -40, height: 0), selectedID: id)
		edited.endDrag(selectedID: id)
		let rendered = edited.framing
		edited.noteSaved(rendered)
		XCTAssertFalse(edited.isReframed(for: id))

		edited.drag(by: CGSize(width: -40, height: 0), selectedID: id)
		edited.noteSaved(rendered)
		XCTAssertTrue(edited.isMoving, "A drag under way goes on")
		XCTAssertTrue(edited.isReframed(for: id))
	}

	func testNoPhotoIsNeverCurrent() {
		var edited = shown()
		edited.show(nil, id: id, savedCrop: closeUp)
		XCTAssertNil(edited.photo)
		XCTAssertFalse(edited.isCurrent(for: id))
		XCTAssertFalse(edited.isCurrent(for: nil))
		XCTAssertEqual(edited.framing, .identity)
	}

	/// The photo shown on a phone where its saved picture shows it.
	private func shown() -> EditedPhoto {
		var edited = EditedPhoto(idiom: .phone)
		layOut(&edited, on: phone)
		edited.show(photo, id: id, savedCrop: closeUp)
		return edited
	}

	private func layOut(_ edited: inout EditedPhoto, on canvas: CGSize) {
		edited.layOut(on: canvas, safeAreaInsets: EdgeInsets(), selectedID: id, savedCrop: closeUp)
	}

	private let photo: UIImage = {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		return UIGraphicsImageRenderer(size: CGSize(width: 90, height: 120), format: format).image { _ in }
	}()
}

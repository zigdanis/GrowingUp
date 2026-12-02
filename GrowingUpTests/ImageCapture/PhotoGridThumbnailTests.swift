import UIKit
import XCTest

@testable import GrowingUp

/// The photo grid reads photos by position and hands each cell a thumbnail stream that ends on its own.
@MainActor
final class PhotoGridThumbnailTests: XCTestCase {
	func testTheGridListsItsPhotosByPosition() {
		let images = [UIImage(), UIImage(), UIImage()]

		let list = PhotoAssetList(previewImages: images)

		XCTAssertEqual(list.count, 3)
		XCTAssertEqual(Array(list.indices), [0, 1, 2])
		XCTAssertTrue(list[1].previewImage === images[1])
		XCTAssertTrue(PhotoAssetList().isEmpty)
	}

	func testAPreviewThumbnailArrivesOnceAndTheStreamEnds() async {
		let image = UIImage()
		let model = PhotoGridViewModel(previewImages: [image])
		let asset = model.assets[0]

		var received: [UIImage] = []
		for await thumbnail in model.thumbnails(for: asset, pixels: 10) {
			received.append(thumbnail.image)
		}

		XCTAssertEqual(received.count, 1)
		XCTAssertTrue(received.first === image)
		XCTAssertTrue(model.shownThumbnail(for: asset, pixels: 10) === image, "A cell moved onto this photo shows it at once")
	}

	func testALowResolutionThumbnailNeverReplacesTheSharpOne() {
		let model = PhotoGridViewModel()
		let asset = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let sharp = Self.image(), blurry = Self.image()

		model.remember(sharp, for: asset, pixels: 100, isSharp: true)
		model.remember(blurry, for: asset, pixels: 100, isSharp: false)

		XCTAssertTrue(model.shownThumbnail(for: asset, pixels: 100) === sharp)
	}

	func testASharpThumbnailIsShownAtOnceWithoutAskingPhotoKit() async {
		let model = PhotoGridViewModel()
		// No PHAsset behind it, so anything the stream yields came from the cache.
		let asset = PhotoAsset(id: "photo", modificationDate: nil)
		let sharp = Self.image()
		model.remember(sharp, for: asset, pixels: 100, isSharp: true)

		var received: [UIImage] = []
		for await thumbnail in model.thumbnails(for: asset, pixels: 100) {
			XCTAssertTrue(thumbnail.isSharp)
			received.append(thumbnail.image)
		}

		XCTAssertEqual(received.count, 1)
		XCTAssertTrue(received.first === sharp)
	}

	func testAnEditedOrResizedPhotoShowsItsPreviousThumbnailUntilTheNewOneArrives() {
		let model = PhotoGridViewModel()
		let original = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let edited = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 2))
		let previous = Self.image()
		model.remember(previous, for: original, pixels: 100, isSharp: true)

		XCTAssertTrue(model.shownThumbnail(for: edited, pixels: 100) === previous)
		XCTAssertTrue(model.shownThumbnail(for: original, pixels: 200) === previous)
		XCTAssertNil(model.shownThumbnail(for: PhotoAsset(id: "other", modificationDate: nil), pixels: 100))
	}

	func testAStaleSharpThumbnailIsNotReusedAfterAnEdit() async {
		let model = PhotoGridViewModel()
		let original = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let edited = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 2))
		model.remember(Self.image(), for: original, pixels: 100, isSharp: true)

		var received = 0
		for await _ in model.thumbnails(for: edited, pixels: 100) { received += 1 }

		XCTAssertEqual(received, 0, "The edited photo is requested again rather than served from the old revision")
	}

	private static func image() -> UIImage {
		UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
	}
}

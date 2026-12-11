import Photos
import UIKit
import XCTest
import os

@testable import GrowingUp

/// The photo grid reads photos by position, computes consistent metrics for pre-warming, cancels off-main thumbnail
/// requests cleanly, and preserves sharp cached thumbnails across edits and resizes.
@MainActor
final class PhotoGridThumbnailTests: XCTestCase {
	func testTheGridListsItsPhotosByPosition() {
		let images = [UIImage(), UIImage(), UIImage()]

		let list = PhotoAssetList(previewImages: images)

		XCTAssertEqual(list.count, 3)
		XCTAssertEqual(Array(list.indices), [0, 1, 2])
		XCTAssertTrue(list[1].previewImage === images[1])
		XCTAssertTrue(PhotoAssetList().isEmpty)
		list.materializeInBackground()
		XCTAssertTrue(list.isSameSnapshot(as: PhotoAssetList(previewImages: images)))
	}

	func testAPreviewThumbnailIsDeliveredAtOnceAsTheFinalOne() {
		let image = UIImage()
		let loader = PhotoThumbnailLoader()
		let asset = PhotoAssetList(previewImages: [image])[0]

		let delivered = Self.deliveries(from: loader, for: asset, pixels: 10)

		XCTAssertEqual(delivered.count, 1)
		XCTAssertTrue(delivered.first?.image === image)
		XCTAssertEqual(delivered.first?.isSharp, true)
		XCTAssertTrue(loader.shownThumbnail(for: asset, pixels: 10) === image, "A cell moved onto this photo shows it at once")
	}

	func testALowResolutionThumbnailNeverReplacesTheSharpOne() {
		let loader = PhotoThumbnailLoader()
		let asset = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let sharp = Self.image(), blurry = Self.image()

		loader.remember(sharp, for: asset, pixels: 100, isSharp: true)
		loader.remember(blurry, for: asset, pixels: 100, isSharp: false)

		XCTAssertTrue(loader.sharpThumbnail(for: asset, pixels: 100) === sharp)
		XCTAssertTrue(loader.shownThumbnail(for: asset, pixels: 100) === sharp)
	}

	func testASharpThumbnailIsShownAtOnceWithoutAskingPhotoKit() {
		let loader = PhotoThumbnailLoader()
		// No PHAsset behind it, so anything delivered came from the cache.
		let asset = PhotoAsset(id: "photo", modificationDate: nil)
		let sharp = Self.image()
		loader.remember(sharp, for: asset, pixels: 100, isSharp: true)

		let delivered = Self.deliveries(from: loader, for: asset, pixels: 100)

		XCTAssertEqual(delivered.count, 1)
		XCTAssertTrue(delivered.first?.image === sharp)
		XCTAssertEqual(delivered.first?.isSharp, true)
	}

	func testAnEditedOrResizedPhotoShowsItsPreviousThumbnailUntilTheNewOneArrives() {
		let loader = PhotoThumbnailLoader()
		let original = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let edited = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 2))
		let previous = Self.image()
		loader.remember(previous, for: original, pixels: 100, isSharp: true)

		XCTAssertTrue(loader.shownThumbnail(for: edited, pixels: 100) === previous)
		XCTAssertTrue(loader.shownThumbnail(for: original, pixels: 200) === previous)
		XCTAssertNil(loader.shownThumbnail(for: PhotoAsset(id: "other", modificationDate: nil), pixels: 100))
	}

	func testAStaleSharpThumbnailIsNotReusedAfterAnEdit() {
		let loader = PhotoThumbnailLoader()
		let original = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 1))
		let edited = PhotoAsset(id: "photo", modificationDate: Date(timeIntervalSinceReferenceDate: 2))
		loader.remember(Self.image(), for: original, pixels: 100, isSharp: true)

		XCTAssertNil(loader.sharpThumbnail(for: edited, pixels: 100))
		XCTAssertTrue(
			Self.deliveries(from: loader, for: edited, pixels: 100).isEmpty,
			"The edited photo is requested again rather than served from the old revision")
	}

	func testAMemoryWarningEmptiesTheThumbnailCaches() {
		let loader = PhotoThumbnailLoader()
		let asset = PhotoAsset(id: "photo", modificationDate: nil)
		loader.remember(Self.image(), for: asset, pixels: 100, isSharp: true)

		loader.clearMemoryCaches()

		XCTAssertNil(loader.shownThumbnail(for: asset, pixels: 100))
	}

	func testPhotoGridMetricsProducesConsistentColumnsAndRoundedPixels() {
		XCTAssertEqual(PhotoGridMetrics.columnCount(for: 390), 3)
		XCTAssertEqual(PhotoGridMetrics.columnCount(for: 440), 3)
		XCTAssertGreaterThan(PhotoGridMetrics.columnCount(for: 768), 3)
		let expectedSide = (402.0 - 4.0) / 3.0
		XCTAssertEqual(PhotoGridMetrics.cellSide(for: 402), expectedSide, accuracy: 0.001)
		XCTAssertEqual(PhotoGridMetrics.thumbnailPixels(forWidth: 402, scale: 3), (expectedSide * 3).rounded())
	}

	func testRequestTokenCancelsBeforeAndAfterAttachExactlyOnce() {
		let earlyToken = PhotoThumbnailRequestToken()
		XCTAssertNil(earlyToken.markCancelled())
		XCTAssertTrue(earlyToken.isCancelled)
		XCTAssertFalse(earlyToken.attach(42))

		let activeToken = PhotoThumbnailRequestToken()
		XCTAssertTrue(activeToken.attach(77))
		XCTAssertEqual(activeToken.markCancelled(), 77)
		XCTAssertNil(activeToken.markCancelled())
	}

	/// What the loader hands back at once, all of it final; a photo with no PHAsset and no cached thumbnail gets nothing.
	private static func deliveries(
		from loader: PhotoThumbnailLoader, for asset: PhotoAsset, pixels: CGFloat
	) -> [(image: UIImage?, isSharp: Bool)] {
		let delivered = OSAllocatedUnfairLock<[(image: UIImage?, isSharp: Bool)]>(uncheckedState: [])
		loader.requestThumbnail(for: asset, pixels: pixels) { image, isSharp, isFinal in
			XCTAssertTrue(isFinal, "A thumbnail at hand is the last one delivered")
			delivered.withLockUnchecked { $0.append((image, isSharp)) }
		}
		return delivered.withLockUnchecked { $0 }
	}

	private static func image() -> UIImage {
		UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
	}
}

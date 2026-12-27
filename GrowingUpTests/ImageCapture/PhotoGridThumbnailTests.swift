import Photos
import UIKit
import XCTest

@testable import GrowingUp

/// A grid cell shows a quick blurry thumbnail before the sharp one, and leaving the screen stops the request.
@MainActor
final class PhotoGridThumbnailTests: XCTestCase {
	private let imageManager = ImageManagerSpy()
	private let asset = PhotoAsset(LibraryAssetStub())
	private let size = CGSize(width: 10, height: 10)

	func testABlurryThumbnailComesBeforeTheSharpOneAndTheSharpOneEndsTheRequest() async {
		let blurry = UIImage()
		let sharp = UIImage()
		imageManager.onCancel = { _ in XCTFail("A finished request must not be cancelled") }
		var thumbnails = PhotoGridViewModel(imageManager: imageManager)
			.thumbnails(for: asset, targetSize: size)
			.makeAsyncIterator()

		imageManager.deliver?(blurry, [PHImageResultIsDegradedKey: true])
		let first = await thumbnails.next()
		imageManager.deliver?(sharp, [PHImageResultIsDegradedKey: false])
		let second = await thumbnails.next()
		let end = await thumbnails.next()

		XCTAssertIdentical(first?.image, blurry)
		XCTAssertEqual(first?.isDegraded, true)
		XCTAssertIdentical(second?.image, sharp)
		XCTAssertEqual(second?.isDegraded, false)
		XCTAssertNil(end)
	}

	func testAFailedSharpThumbnailEndsTheRequest() async {
		var thumbnails = PhotoGridViewModel(imageManager: imageManager)
			.thumbnails(for: asset, targetSize: size)
			.makeAsyncIterator()

		imageManager.deliver?(nil, [PHImageErrorKey: CocoaError(.fileReadUnknown)])
		let end = await thumbnails.next()

		XCTAssertNil(end)
	}

	func testLeavingTheScreenCancelsTheRequest() async {
		let cancelled = expectation(description: "The request was cancelled")
		imageManager.onCancel = { requestID in
			XCTAssertEqual(requestID, ImageManagerSpy.requestID)
			cancelled.fulfill()
		}
		let thumbnails = PhotoGridViewModel(imageManager: imageManager).thumbnails(for: asset, targetSize: size)
		let cell = Task { for await _ in thumbnails {} }

		cell.cancel()

		await fulfillment(of: [cancelled], timeout: 30)
	}
}

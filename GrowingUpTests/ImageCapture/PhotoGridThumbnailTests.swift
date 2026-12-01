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
		for await thumbnail in model.thumbnails(for: asset, targetSize: CGSize(width: 10, height: 10)) {
			received.append(thumbnail)
		}

		XCTAssertEqual(received.count, 1)
		XCTAssertTrue(received.first === image)
		XCTAssertTrue(model.shownThumbnail(for: asset) === image, "A cell moved onto this photo shows it at once")
	}
}

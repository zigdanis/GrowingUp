import UIKit
import UniformTypeIdentifiers
import XCTest

@testable import GrowingUp

/// A photo picked in the system picker loads its data only when asked, and a stopped import never waits on it.
final class LibraryPhotoTests: XCTestCase {
	func testAPickedPhotoLoadsAsAWorkingImage() async throws {
		let png = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 20)).pngData { context in
			UIColor.systemTeal.setFill()
			context.fill(CGRect(x: 0, y: 0, width: 30, height: 20))
		}
		let provider = NSItemProvider(item: png as NSData, typeIdentifier: UTType.png.identifier)

		let picked = try await LibraryPhoto(provider: provider).load()

		XCTAssertEqual(picked.image.size.width / picked.image.size.height, 1.5, accuracy: 0.01)
		XCTAssertNil(picked.takenDay, "A file without EXIF has no capture date")
	}

	func testCancellingEndsTheWaitEvenWhenTheProviderNeverAnswers() async throws {
		let asked = expectation(description: "The provider was asked for its data")
		let provider = NSItemProvider()
		provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { _ in
			asked.fulfill()
			return nil
		}
		let ended = expectation(description: "The wait ended")
		let loading = Task {
			do {
				_ = try await LibraryPhoto.data(of: provider)
				XCTFail("A load that never answers can't succeed")
			} catch {
				XCTAssertTrue(error is CancellationError)
			}
			ended.fulfill()
		}
		await fulfillment(of: [asked], timeout: 30)

		loading.cancel()

		await fulfillment(of: [ended], timeout: 30)
	}
}

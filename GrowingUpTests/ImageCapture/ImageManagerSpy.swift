import Photos
import UIKit

/// Holds the last thumbnail request so a test can answer it, and records what was cancelled.
final class ImageManagerSpy: PHImageManager, @unchecked Sendable {
	static let requestID: PHImageRequestID = 7

	private(set) var deliver: ((UIImage?, [AnyHashable: Any]?) -> Void)?
	var onCancel: ((PHImageRequestID) -> Void)?

	override func requestImage(
		for asset: PHAsset,
		targetSize: CGSize,
		contentMode: PHImageContentMode,
		options: PHImageRequestOptions?,
		resultHandler: @escaping (UIImage?, [AnyHashable: Any]?) -> Void
	) -> PHImageRequestID {
		deliver = resultHandler
		return Self.requestID
	}

	override func cancelImageRequest(_ requestID: PHImageRequestID) {
		onCancel?(requestID)
	}
}

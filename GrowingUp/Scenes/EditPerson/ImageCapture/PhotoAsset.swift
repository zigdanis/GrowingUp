import Photos
import UIKit

/// A single photo-library asset, adapted for SwiftUI identity.
struct PhotoAsset: Identifiable, Equatable {
	let id: String
	let asset: PHAsset?
	let previewImage: UIImage?
	/// Changes when the photo is edited, so its thumbnail is fetched again.
	let thumbnailKey: String

	init(_ asset: PHAsset) {
		id = asset.localIdentifier
		self.asset = asset
		previewImage = nil
		thumbnailKey = "\(asset.localIdentifier)@\(asset.modificationDate?.timeIntervalSinceReferenceDate ?? 0)"
	}

	init(previewImage: UIImage) {
		id = UUID().uuidString
		asset = nil
		self.previewImage = previewImage
		thumbnailKey = id
	}

	static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

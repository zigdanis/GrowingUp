import Photos
import UIKit

/// The photos the grid shows, read from PhotoKit only for the cells on screen.
///
/// A `PHFetchResult` loads its assets in batches as they are accessed, so a library of any size opens in constant
/// time; copying it into an array would load every asset up front.
struct PhotoAssetList: RandomAccessCollection {
	private let fetchResult: PHFetchResult<PHAsset>?
	private let previews: [PhotoAsset]

	/// No photos, as when access is denied.
	init() {
		fetchResult = nil
		previews = []
	}

	init(_ fetchResult: PHFetchResult<PHAsset>) {
		self.fetchResult = fetchResult
		previews = []
	}

	init(previewImages: [UIImage]) {
		fetchResult = nil
		previews = previewImages.map(PhotoAsset.init(previewImage:))
	}

	var startIndex: Int { 0 }

	var endIndex: Int { fetchResult?.count ?? previews.count }

	subscript(position: Int) -> PhotoAsset {
		guard let fetchResult else { return previews[position] }
		return PhotoAsset(fetchResult.object(at: position))
	}

	/// The photos after a library change, or nil when the change leaves them as they are.
	func applying(_ change: PHChange) -> PhotoAssetList? {
		guard let fetchResult, let details = change.changeDetails(for: fetchResult) else { return nil }
		return PhotoAssetList(details.fetchResultAfterChanges)
	}
}

import Foundation
import Photos
import UIKit

/// The photos the grid shows: opens in O(1) over a `PHFetchResult`, then materializes its `[PhotoAsset]` array on a
/// background queue so fast scrolling never triggers `PHFetchResult` batch faulting or string formatting on `@MainActor`.
struct PhotoAssetList: RandomAccessCollection, @unchecked Sendable {
	private let fetchResult: PHFetchResult<PHAsset>?
	private let materialized: MaterializedPhotoAssets?
	private let previews: [PhotoAsset]
	private let changeFromPrevious: PHFetchResultChangeDetails<PHAsset>?
	private let previousFetchResult: PHFetchResult<PHAsset>?

	/// No photos, as when access is denied.
	init() {
		fetchResult = nil
		materialized = nil
		previews = []
		changeFromPrevious = nil
		previousFetchResult = nil
	}

	init(_ fetchResult: PHFetchResult<PHAsset>) {
		self.fetchResult = fetchResult
		materialized = MaterializedPhotoAssets()
		previews = []
		changeFromPrevious = nil
		previousFetchResult = nil
	}

	private init(
		fetchResult: PHFetchResult<PHAsset>,
		previous: PHFetchResult<PHAsset>,
		details: PHFetchResultChangeDetails<PHAsset>
	) {
		self.fetchResult = fetchResult
		materialized = MaterializedPhotoAssets()
		previews = []
		previousFetchResult = previous
		changeFromPrevious = details
	}

	init(previewImages: [UIImage]) {
		fetchResult = nil
		materialized = nil
		previews = previewImages.map(PhotoAsset.init(previewImage:))
		changeFromPrevious = nil
		previousFetchResult = nil
	}

	var startIndex: Int { 0 }

	var endIndex: Int { fetchResult?.count ?? previews.count }

	subscript(position: Int) -> PhotoAsset {
		if let items = materialized?.load(), position < items.count {
			return items[position]
		}
		guard let fetchResult else { return previews[position] }
		return PhotoAsset(fetchResult.object(at: position))
	}

	/// Builds every `PhotoAsset` value, revision key included, off the main thread so that scrolling later reads a Swift
	/// array instead of faulting PhotoKit batches. It works in chunks and stops as soon as `shouldContinue` says a newer
	/// snapshot replaced this one or the photos were let go.
	func materializeInBackground(while shouldContinue: () -> Bool = { true }) {
		guard let fetchResult, let materialized, materialized.load() == nil else { return }
		let total = fetchResult.count
		var built: [PhotoAsset] = []
		built.reserveCapacity(total)
		var start = 0
		while start < total {
			guard shouldContinue() else { return }
			let end = Swift.min(start + 500, total)
			for asset in fetchResult.objects(at: IndexSet(integersIn: start..<end)) {
				built.append(PhotoAsset(asset))
			}
			start = end
		}
		materialized.store(built)
	}

	func isSameSnapshot(as other: PhotoAssetList) -> Bool {
		if let lhs = fetchResult, let rhs = other.fetchResult {
			return lhs === rhs
		}
		return fetchResult == nil && other.fetchResult == nil && count == other.count
	}

	func incrementalChanges(from previous: PhotoAssetList) -> PHFetchResultChangeDetails<PHAsset>? {
		guard let prevFetch = previous.fetchResult,
			previousFetchResult === prevFetch,
			let details = changeFromPrevious,
			details.hasIncrementalChanges
		else { return nil }
		return details
	}

	/// The photos after a library change, or nil when the change leaves them as they are.
	func applying(_ change: PHChange) -> PhotoAssetList? {
		guard let fetchResult, let details = change.changeDetails(for: fetchResult) else { return nil }
		return PhotoAssetList(
			fetchResult: details.fetchResultAfterChanges,
			previous: fetchResult,
			details: details
		)
	}
}

import Foundation

/// The `PhotoAsset` values of one fetch result, built once on a background queue and then read from any thread.
final class MaterializedPhotoAssets: @unchecked Sendable {
	private let lock = NSLock()
	private var items: [PhotoAsset]?

	func load() -> [PhotoAsset]? {
		lock.lock()
		defer { lock.unlock() }
		return items
	}

	func store(_ assets: [PhotoAsset]) {
		lock.lock()
		items = assets
		lock.unlock()
	}
}

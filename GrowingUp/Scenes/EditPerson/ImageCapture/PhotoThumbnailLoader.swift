import Photos
import UIKit

/// Off-main-thread PhotoKit thumbnail loader with bounded background display-decoding and strictly costed caches.
///
/// Submitting requests on a serial queue and decoding on a bounded `OperationQueue` keeps PhotoKit locks and
/// ImageIO decompression off `@MainActor` without starving CoreAnimation during fast scrolling.
final class PhotoThumbnailLoader: @unchecked Sendable {
	let imageManager = PHCachingImageManager()
	/// Sharp thumbnails keyed by photo revision and pixel size; served directly without asking PhotoKit again.
	private let sharpThumbnails: NSCache<NSString, UIImage> = {
		let cache = NSCache<NSString, UIImage>()
		cache.totalCostLimit = 48 * 1024 * 1024
		return cache
	}()
	/// Most recently delivered thumbnail of any quality per photo ID, shown as a non-blank placeholder when a photo
	/// is edited or resized while its new sharp thumbnail loads. Strictly costed so evicted images are never retained.
	private let fallbackThumbnails: NSCache<NSString, UIImage> = {
		let cache = NSCache<NSString, UIImage>()
		cache.totalCostLimit = 16 * 1024 * 1024
		return cache
	}()

	private let epochLock = NSLock()
	private var cacheEpoch: UInt64 = 0

	private let submitQueue = DispatchQueue(
		label: "pro.ziganshin.GrowingUp.photoSubmit",
		qos: .userInitiated
	)
	private let decodeQueue: OperationQueue = {
		let queue = OperationQueue()
		queue.name = "pro.ziganshin.GrowingUp.photoDecode"
		queue.qualityOfService = .userInitiated
		queue.maxConcurrentOperationCount = 3
		return queue
	}()
	private var memoryObserver: NSObjectProtocol?

	init() {
		imageManager.allowsCachingHighQualityImages = true
		memoryObserver = NotificationCenter.default.addObserver(
			forName: UIApplication.didReceiveMemoryWarningNotification,
			object: nil,
			queue: nil
		) { [weak self] _ in
			self?.clearMemoryCaches()
		}
	}

	deinit {
		if let memoryObserver {
			NotificationCenter.default.removeObserver(memoryObserver)
		}
	}

	/// Clears cached thumbnails and advances the cache epoch so in-flight decodes cannot immediately refill memory.
	func clearMemoryCaches() {
		epochLock.lock()
		defer { epochLock.unlock() }
		cacheEpoch &+= 1
		sharpThumbnails.removeAllObjects()
		fallbackThumbnails.removeAllObjects()
	}

	/// The best thumbnail of this photo already at hand: its sharp one at this size, or else the latest shown.
	func shownThumbnail(for asset: PhotoAsset, pixels: CGFloat) -> UIImage? {
		asset.previewImage
			?? sharpThumbnails.object(forKey: Self.sharpKey(asset, pixels))
			?? fallbackThumbnails.object(forKey: asset.id as NSString)
	}

	func sharpThumbnail(for asset: PhotoAsset, pixels: CGFloat) -> UIImage? {
		asset.previewImage ?? sharpThumbnails.object(forKey: Self.sharpKey(asset, pixels))
	}

	/// Keeps a delivered thumbnail. A low-resolution one only stands in until the sharp one arrives and never replaces it.
	func remember(_ image: UIImage, for asset: PhotoAsset, pixels: CGFloat, isSharp: Bool) {
		store(image, for: asset, pixels: pixels, isSharp: isSharp, from: (currentEpoch(), nil))
	}

	/// Asks PhotoKit for a grid thumbnail off the main thread and display-decodes it in the background. `onImage` gets a
	/// quick low-resolution image first when PhotoKit has one, then the sharp one; `isFinal` marks the last call.
	@discardableResult
	func requestThumbnail(
		for asset: PhotoAsset,
		pixels: CGFloat,
		onImage: @escaping @Sendable (_ image: UIImage?, _ isSharp: Bool, _ isFinal: Bool) -> Void
	) -> PhotoThumbnailRequestToken? {
		if let cached = sharpThumbnail(for: asset, pixels: pixels) {
			onImage(cached, true, true)
			return nil
		}
		guard let photoAsset = asset.asset else { return nil }
		let token = PhotoThumbnailRequestToken()
		let epoch = currentEpoch()
		submitQueue.async { [weak self] in
			guard let self, !token.isCancelled else {
				onImage(nil, false, true)
				return
			}
			let options = Self.makeOptions(deliveryMode: .opportunistic, networkAccessAllowed: true)
			let requestID = imageManager.requestImage(
				for: photoAsset, targetSize: CGSize(width: pixels, height: pixels), contentMode: .aspectFill, options: options
			) { [weak self] image, info in
				let isCancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
				let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
				let isFinal = !isDegraded || isCancelled || info?[PHImageErrorKey] != nil
				guard let self, !isCancelled, !token.isCancelled, let image else {
					if isFinal { onImage(nil, false, true) }
					return
				}
				decodeQueue.addOperation { [weak self] in
					guard let self, !token.isCancelled else {
						if isFinal { onImage(nil, false, true) }
						return
					}
					let decoded = image.preparingForDisplay() ?? image
					store(decoded, for: asset, pixels: pixels, isSharp: !isDegraded, from: (epoch, token))
					onImage(decoded, !isDegraded, isFinal)
				}
			}
			if !token.attach(requestID), requestID != PHInvalidImageRequestID {
				imageManager.cancelImageRequest(requestID)
			}
		}
		return token
	}

	func cancel(_ token: PhotoThumbnailRequestToken?) {
		guard let requestID = token?.markCancelled() else { return }
		let manager = imageManager
		submitQueue.async {
			manager.cancelImageRequest(requestID)
		}
	}

	/// Pre-decodes the leading screen of local thumbnails off the main thread so the grid opens filled on frame 0.
	func prewarmLeading(from list: PhotoAssetList, pixels: CGFloat, count: Int = 24) {
		let limit = min(list.count, count)
		guard limit > 0, pixels > 0 else { return }
		let targetSize = CGSize(width: pixels, height: pixels)
		let options = Self.makeOptions(deliveryMode: .highQualityFormat, networkAccessAllowed: false)
		let manager = imageManager
		let epoch = currentEpoch()

		submitQueue.async { [weak self] in
			guard let self else { return }
			for index in 0..<limit {
				guard self.currentEpoch() == epoch else { return }
				let item = list[index]
				guard self.sharpThumbnails.object(forKey: Self.sharpKey(item, pixels)) == nil,
					let phAsset = item.asset
				else { continue }
				manager.requestImage(
					for: phAsset, targetSize: targetSize, contentMode: .aspectFill, options: options
				) { [weak self] image, info in
					let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
					guard let image, !isDegraded else { return }
					self?.decodeQueue.addOperation { [weak self] in
						guard let self, self.currentEpoch() == epoch else { return }
						let decoded = image.preparingForDisplay() ?? image
						self.storePrewarmed(decoded, for: item, pixels: pixels, epoch: epoch)
					}
				}
			}
		}
	}

	// MARK: - Private

	private func currentEpoch() -> UInt64 {
		epochLock.lock()
		defer { epochLock.unlock() }
		return cacheEpoch
	}

	/// A prewarmed thumbnail fills only the sharp cache, keyed by revision. It has no request a cell could cancel, so it
	/// never touches the per-photo stand-in, which a newer revision of an edited photo may already hold.
	private func storePrewarmed(_ image: UIImage, for asset: PhotoAsset, pixels: CGFloat, epoch: UInt64) {
		epochLock.lock()
		defer { epochLock.unlock() }
		guard cacheEpoch == epoch else { return }
		sharpThumbnails.setObject(image, forKey: Self.sharpKey(asset, pixels), cost: Self.cost(of: image))
	}

	/// Caches a thumbnail unless the caches were cleared after its request started or that request was cancelled, which
	/// also keeps a cancelled request for an older revision of an edited photo from replacing the newer one's stand-in.
	private func store(
		_ image: UIImage, for asset: PhotoAsset, pixels: CGFloat, isSharp: Bool,
		from request: (epoch: UInt64, token: PhotoThumbnailRequestToken?)
	) {
		// Holding the lock keeps a memory warning from clearing the caches between this check and the insertion.
		epochLock.lock()
		defer { epochLock.unlock() }
		guard cacheEpoch == request.epoch, request.token?.isCancelled != true else { return }
		let cost = Self.cost(of: image)
		fallbackThumbnails.setObject(image, forKey: asset.id as NSString, cost: cost)
		if isSharp {
			sharpThumbnails.setObject(image, forKey: Self.sharpKey(asset, pixels), cost: cost)
		}
	}

	private static func cost(of image: UIImage) -> Int {
		max(1, (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0))
	}

	/// Exact resizing hands back images at the cell's pixel size, so nothing larger is decoded or scaled per frame.
	private static func makeOptions(
		deliveryMode: PHImageRequestOptionsDeliveryMode, networkAccessAllowed: Bool
	) -> PHImageRequestOptions {
		let options = PHImageRequestOptions()
		options.deliveryMode = deliveryMode
		options.resizeMode = .exact
		options.isNetworkAccessAllowed = networkAccessAllowed
		return options
	}

	private static func sharpKey(_ asset: PhotoAsset, _ pixels: CGFloat) -> NSString {
		"\(asset.thumbnailKey) \(Int(pixels.rounded()))" as NSString
	}
}

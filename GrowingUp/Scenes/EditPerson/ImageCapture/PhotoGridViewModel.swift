//
//  PhotoGridViewModel.swift
//  GrowingUp
//
//  Owns the PhotoKit state machine for the custom photo grid: authorization,
//  asset fetching, thumbnail delivery, single-select working-image loading,
//  and live updates on library changes (incl. full <-> limited transitions).
//

import Core
import Photos
import PhotosUI
import SwiftUI

@MainActor
@Observable
final class PhotoGridViewModel: NSObject {

	private(set) var authState: PhotoAuthState = .notDetermined
	private(set) var assets = PhotoAssetList()
	/// True while a tapped asset's working image is being prepared.
	private(set) var isPreparingSelection = false
	/// 0...1 while an iCloud original downloads; drives a determinate bar.
	private(set) var selectionProgress: Double = 0
	/// Set when loading the photo fails; drives a retry alert.
	private(set) var selectionFailed = false

	@ObservationIgnored private let imageManager = PHCachingImageManager()
	/// Recently shown thumbnails under two keys: the sharp one for a photo's revision and size, which a cell shows
	/// without asking PhotoKit again, and the latest one of any quality for the photo, which a cell moved to it or a
	/// cell whose photo was just edited shows instead of going blank while its request runs.
	@ObservationIgnored private let shownThumbnails: NSCache<NSString, UIImage> = {
		let cache = NSCache<NSString, UIImage>()
		cache.totalCostLimit = 64 * 1024 * 1024
		return cache
	}()
	@ObservationIgnored private var registered = false
	@ObservationIgnored private var selectionRequestID: PHImageRequestID?
	@ObservationIgnored private var selectionTask: Task<Void, Never>?
	@ObservationIgnored private let isPreview: Bool

	override init() {
		isPreview = false
		super.init()
	}

	init(previewImages: [UIImage]) {
		authState = .full
		assets = PhotoAssetList(previewImages: previewImages)
		isPreview = true
		super.init()
	}

	// MARK: - Lifecycle

	func onAppear() async {
		guard !isPreview else { return }
		let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
		if status == .notDetermined {
			let granted = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
			apply(granted)
		} else {
			apply(status)
		}
	}

	private func apply(_ status: PHAuthorizationStatus) {
		authState = PhotoAuthState(status)
		guard authState.showsGrid else {
			assets = PhotoAssetList()
			return
		}
		registerObserverIfNeeded()
		reloadFetch()
	}

	private func reloadFetch() {
		let options = PHFetchOptions()
		options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
		assets = PhotoAssetList(PHAsset.fetchAssets(with: .image, options: options))
	}

	/// Applies only what changed in the shown photos, or fetches again when access itself changed (full <-> limited
	/// <-> denied).
	private func libraryDidChange(_ change: PHChange) {
		let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
		guard PhotoAuthState(status) == authState else {
			apply(status)
			return
		}
		if let updated = assets.applying(change) { assets = updated }
	}

	// MARK: - Thumbnails

	/// The best thumbnail of this photo already at hand: its sharp one at this size, or else the latest shown.
	func shownThumbnail(for asset: PhotoAsset, pixels: CGFloat) -> UIImage? {
		asset.previewImage
			?? shownThumbnails.object(forKey: Self.sharpKey(asset, pixels))
			?? shownThumbnails.object(forKey: asset.id as NSString)
	}

	/// Keeps a delivered thumbnail. A low-resolution one only stands in until the sharp one arrives and never replaces it.
	func remember(_ image: UIImage, for asset: PhotoAsset, pixels: CGFloat, isSharp: Bool) {
		Self.store(image, in: shownThumbnails, for: asset, pixels: pixels, isSharp: isSharp)
	}

	/// Callable from PhotoKit's handler on any thread: `NSCache` is thread-safe.
	private nonisolated static func store(
		_ image: UIImage, in cache: NSCache<NSString, UIImage>, for asset: PhotoAsset, pixels: CGFloat, isSharp: Bool
	) {
		let cost = (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0)
		// A sharp image is stored under both keys but counted once against the limit.
		cache.setObject(image, forKey: asset.id as NSString, cost: isSharp ? 0 : cost)
		if isSharp { cache.setObject(image, forKey: sharpKey(asset, pixels), cost: cost) }
	}

	private nonisolated static func sharpKey(_ asset: PhotoAsset, _ pixels: CGFloat) -> NSString {
		"\(asset.thumbnailKey) \(Int(pixels.rounded()))" as NSString
	}

	/// A grid thumbnail: a quick low-resolution image first, then a sharp one, or the sharp one at once when it was
	/// shown before. Ending the iteration early, for example when the cell scrolls away, cancels the request, so a
	/// fast scroll leaves no queue of downloads behind it.
	func thumbnails(for asset: PhotoAsset, pixels: CGFloat) -> AsyncStream<(image: UIImage, isSharp: Bool)> {
		if let image = asset.previewImage ?? shownThumbnails.object(forKey: Self.sharpKey(asset, pixels)) {
			return AsyncStream { continuation in
				continuation.yield((image, true))
				continuation.finish()
			}
		}
		guard let photoAsset = asset.asset else { return AsyncStream { $0.finish() } }
		let imageManager = imageManager
		let shownThumbnails = shownThumbnails
		return AsyncStream { continuation in
			let options = PHImageRequestOptions()
			options.deliveryMode = .opportunistic
			options.resizeMode = .fast
			options.isNetworkAccessAllowed = true
			// PhotoKit may call this on any thread, even before `requestImage` returns, so it touches only the
			// thread-safe cache and continuation; the stream drops anything yielded after `finish`.
			let requestID = imageManager.requestImage(
				for: photoAsset, targetSize: CGSize(width: pixels, height: pixels), contentMode: .aspectFill, options: options
			) { image, info in
				let isCancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
				let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
				if let image, !isCancelled {
					Self.store(image, in: shownThumbnails, for: asset, pixels: pixels, isSharp: !isDegraded)
					continuation.yield((image, !isDegraded))
				}
				if !isDegraded || isCancelled || info?[PHImageErrorKey] != nil { continuation.finish() }
			}
			continuation.onTermination = { termination in
				guard case .cancelled = termination, requestID != PHInvalidImageRequestID else { return }
				imageManager.cancelImageRequest(requestID)
			}
		}
	}

	// MARK: - Single selection -> working image

	func select(_ asset: PhotoAsset, completion: @escaping (PickedPhoto) -> Void) {
		guard !isPreparingSelection else { return }
		if let previewImage = asset.previewImage {
			completion(PickedPhoto(image: previewImage))
			return
		}
		guard let photoAsset = asset.asset else { return }
		isPreparingSelection = true
		selectionProgress = 0
		selectionFailed = false
		selectionTask = Task {
			do {
				let (data, orientation) = try await imageData(for: photoAsset)
				let image = try await WorkingImage.decode(data, orientation: orientation)
				let now = Date()
				let takenDay =
					PhotoCaptureDate.extractDay(from: data, now: now)
					?? PhotoCaptureDate.fallbackDay(
						assetCreationDate: photoAsset.creationDate, isScreenshot: photoAsset.mediaSubtypes.contains(.photoScreenshot), now: now)
				try Task.checkCancellation()
				resetSelection()
				completion(PickedPhoto(image: image, takenDay: takenDay, dateSource: .exif))
			} catch {
				// A selection cancelled by the user was already reset by `cancelSelection`.
				if !Task.isCancelled { failSelection() }
			}
		}
	}

	/// The asset's current image data and the orientation Photos shows it in, downloaded from iCloud when needed.
	private func imageData(for asset: PHAsset) async throws -> (Data, CGImagePropertyOrientation) {
		try Task.checkCancellation()
		let options = PHImageRequestOptions()
		options.isNetworkAccessAllowed = true
		// Called on a background queue while an iCloud original downloads.
		options.progressHandler = { [weak self] progress, _, _, _ in
			Task { @MainActor in
				guard let self, self.isPreparingSelection else { return }
				self.selectionProgress = progress
			}
		}
		// PhotoKit calls the handler exactly once, also when the request is cancelled.
		return try await withCheckedThrowingContinuation { continuation in
			selectionRequestID = imageManager.requestImageDataAndOrientation(for: asset, options: options) { data, _, orientation, info in
				if let data {
					continuation.resume(returning: (data, orientation))
				} else if (info?[PHImageCancelledKey] as? Bool) ?? false {
					continuation.resume(throwing: CancellationError())
				} else {
					continuation.resume(throwing: info?[PHImageErrorKey] as? Error ?? CocoaError(.fileReadUnknown))
				}
			}
		}
	}

	/// Cancels an in-flight load (e.g. a slow iCloud download) or decode.
	func cancelSelection() {
		selectionTask?.cancel()
		if let id = selectionRequestID {
			imageManager.cancelImageRequest(id)
		}
		resetSelection()
	}

	func dismissError() {
		selectionFailed = false
	}

	private func resetSelection() {
		selectionTask = nil
		selectionRequestID = nil
		isPreparingSelection = false
		selectionProgress = 0
	}

	private func failSelection() {
		resetSelection()
		selectionFailed = true
	}

	// MARK: - Limited library management

	func presentLimitedPicker(from viewController: UIViewController) {
		PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: viewController)
	}

	// MARK: - Change observation

	private func registerObserverIfNeeded() {
		guard !registered else { return }
		PHPhotoLibrary.shared().register(self)
		registered = true
	}

	deinit {
		if registered {
			PHPhotoLibrary.shared().unregisterChangeObserver(self)
		}
	}
}

extension PhotoGridViewModel: PHPhotoLibraryChangeObserver {
	nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
		// The main queue keeps the changes in order: each one is described relative to the photos the previous one left.
		DispatchQueue.main.async {
			MainActor.assumeIsolated { self.libraryDidChange(changeInstance) }
		}
	}
}

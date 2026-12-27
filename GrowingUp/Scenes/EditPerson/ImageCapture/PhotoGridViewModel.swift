//
//  PhotoGridViewModel.swift
//  GrowingUp
//
//  Owns the PhotoKit state machine for the custom photo grid: authorization,
//  asset fetching, thumbnail delivery, single-select working-image loading,
//  and live refresh on library changes (incl. full <-> limited transitions).
//

import Core
import Photos
import PhotosUI
import SwiftUI

@MainActor
@Observable
final class PhotoGridViewModel: NSObject {

	private(set) var authState: PhotoAuthState = .notDetermined
	private(set) var assets: [PhotoAsset] = []
	/// True while a tapped asset's working image is being prepared.
	private(set) var isPreparingSelection = false
	/// 0...1 while an iCloud original downloads; drives a determinate bar.
	private(set) var selectionProgress: Double = 0
	/// Set when loading the photo fails; drives a retry alert.
	private(set) var selectionFailed = false

	@ObservationIgnored private let imageManager: PHImageManager
	@ObservationIgnored private var fetchResult: PHFetchResult<PHAsset>?
	@ObservationIgnored private var registered = false
	@ObservationIgnored private var selectionRequestID: PHImageRequestID?
	@ObservationIgnored private var selectionTask: Task<Void, Never>?
	@ObservationIgnored private let isPreview: Bool

	init(imageManager: PHImageManager = PHCachingImageManager()) {
		self.imageManager = imageManager
		isPreview = false
		super.init()
	}

	init(previewImages: [UIImage]) {
		imageManager = PHCachingImageManager()
		authState = .full
		assets = previewImages.map(PhotoAsset.init(previewImage:))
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
			assets = []
			return
		}
		registerObserverIfNeeded()
		reloadFetch()
	}

	private func reloadFetch() {
		let options = PHFetchOptions()
		options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
		let result = PHAsset.fetchAssets(with: .image, options: options)
		fetchResult = result
		var items: [PhotoAsset] = []
		items.reserveCapacity(result.count)
		result.enumerateObjects { asset, _, _ in items.append(PhotoAsset(asset)) }
		assets = items
	}

	// MARK: - Thumbnails

	/// A grid thumbnail, best effort first: usually a quick blurry image and then the sharp one.
	/// Ending the iteration early, as a cell does when it leaves the screen, cancels the PhotoKit request.
	func thumbnails(for asset: PhotoAsset, targetSize: CGSize) -> AsyncStream<(image: UIImage, isDegraded: Bool)> {
		AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
			guard let photoAsset = asset.asset else {
				if let previewImage = asset.previewImage { continuation.yield((previewImage, false)) }
				continuation.finish()
				return
			}
			let options = PHImageRequestOptions()
			options.deliveryMode = .opportunistic
			options.resizeMode = .exact
			options.isNetworkAccessAllowed = true
			// The result handler can fire off the main thread for iCloud assets.
			let requestID = imageManager.requestImage(
				for: photoAsset,
				targetSize: targetSize,
				contentMode: .aspectFill,
				options: options
			) { @Sendable image, info in
				let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
				if let image { continuation.yield((image, isDegraded)) }
				if !isDegraded { continuation.finish() }
			}
			continuation.onTermination = { [imageManager] termination in
				if case .cancelled = termination { imageManager.cancelImageRequest(requestID) }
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
		Task { @MainActor in
			// Authorization may have flipped (full <-> limited) and/or the
			// permitted asset set may have changed — re-read both.
			apply(PHPhotoLibrary.authorizationStatus(for: .readWrite))
		}
	}
}

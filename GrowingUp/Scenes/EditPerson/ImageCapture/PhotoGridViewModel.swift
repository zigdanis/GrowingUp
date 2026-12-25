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

	@ObservationIgnored let store: PhotoLibraryWarmStore
	@ObservationIgnored private var changeListenerToken: UUID?
	@ObservationIgnored private var loadGeneration: UInt64 = 0
	@ObservationIgnored private var selectionRequestID: PHImageRequestID?
	@ObservationIgnored private var selectionTask: Task<Void, Never>?
	@ObservationIgnored private let isPreview: Bool

	init(store: PhotoLibraryWarmStore = .shared) {
		self.store = store
		isPreview = false
		super.init()
		if let (warmAuth, warmAssets) = store.cachedSnapshot() {
			authState = warmAuth
			assets = warmAssets
			registerChangeListenerIfNeeded()
		}
	}

	init(previewImages: [UIImage]) {
		store = PhotoLibraryWarmStore()
		authState = .full
		assets = PhotoAssetList(previewImages: previewImages)
		isPreview = true
		super.init()
	}

	deinit {
		if let token = changeListenerToken {
			store.removeChangeListener(token)
		}
	}

	// MARK: - Lifecycle

	func onAppear() async {
		guard !isPreview else { return }
		let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
		if status == .notDetermined {
			let granted = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
			await apply(granted)
		} else {
			await apply(status)
		}
	}

	private func apply(_ status: PHAuthorizationStatus) async {
		loadGeneration &+= 1
		let expectedGeneration = loadGeneration
		let nextAuth = PhotoAuthState(status)
		authState = nextAuth
		guard nextAuth.showsGrid else {
			assets = PhotoAssetList()
			return
		}
		registerChangeListenerIfNeeded()
		let snapshot = await store.loadLibrary(for: status)
		guard loadGeneration == expectedGeneration else { return }
		showLatest(snapshot)
	}

	/// Shows the store's newest photos rather than the snapshot handed over, which a later library change may have
	/// already replaced, and never photos fetched for an access level the person has since changed.
	private func showLatest(_ delivered: PhotoLibraryWarmStore.Snapshot) {
		let latest = store.cachedSnapshot() ?? delivered
		guard latest.authState == PhotoAuthState(PHPhotoLibrary.authorizationStatus(for: .readWrite)) else { return }
		authState = latest.authState
		assets = latest.assets
	}

	private func registerChangeListenerIfNeeded() {
		guard changeListenerToken == nil else { return }
		changeListenerToken = store.addChangeListener { [weak self] snapshot in
			self?.showLatest(snapshot)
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
						assetCreationDate: photoAsset.creationDate,
						isScreenshot: photoAsset.mediaSubtypes.contains(.photoScreenshot),
						now: now
					)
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
		let manager = store.imageManager
		// PhotoKit calls the handler exactly once, also when the request is cancelled.
		return try await withCheckedThrowingContinuation { continuation in
			selectionRequestID = manager.requestImageDataAndOrientation(for: asset, options: options) { data, _, orientation, info in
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
			store.imageManager.cancelImageRequest(id)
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
}

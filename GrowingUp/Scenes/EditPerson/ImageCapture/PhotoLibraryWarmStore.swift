import Photos
import UIKit

/// Shared, off-main-thread PhotoKit library fetch, background asset materialization, and change-observer store.
///
/// The store owns the single `PHPhotoLibraryChangeObserver`, applies every library delta once (even while the picker
/// is closed), validates authorization generations before publishing, and broadcasts snapshots to all listeners.
final class PhotoLibraryWarmStore: NSObject, @unchecked Sendable {
	typealias Snapshot = (authState: PhotoAuthState, assets: PhotoAssetList)

	static let shared = PhotoLibraryWarmStore()

	let thumbnails = PhotoThumbnailLoader()
	var imageManager: PHCachingImageManager { thumbnails.imageManager }

	private let fetchQueue = DispatchQueue(
		label: "pro.ziganshin.GrowingUp.photoLibraryFetch",
		qos: .userInitiated
	)
	private let materializeQueue = DispatchQueue(
		label: "pro.ziganshin.GrowingUp.photoMaterialize",
		qos: .utility
	)
	private let stateLock = NSLock()
	private var cachedAuthState: PhotoAuthState?
	private var cachedAssets: PhotoAssetList?
	private var generation: UInt64 = 0
	private var inFlightGeneration: UInt64?
	private var inFlightAuthState: PhotoAuthState?
	private var isRegistered = false
	private var pendingContinuations: [(generation: UInt64, continuation: CheckedContinuation<Snapshot, Never>)] = []
	private var changeListeners: [UUID: @MainActor @Sendable (Snapshot) -> Void] = [:]
	private var memoryObserver: NSObjectProtocol?

	override init() {
		super.init()
		memoryObserver = NotificationCenter.default.addObserver(
			forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil
		) { [weak self] _ in
			self?.releaseSnapshotIfUnused()
		}
	}

	deinit {
		if let memoryObserver {
			NotificationCenter.default.removeObserver(memoryObserver)
		}
		let shouldUnregister = withStateLock { isRegistered }
		if shouldUnregister {
			PHPhotoLibrary.shared().unregisterChangeObserver(self)
		}
	}

	/// Pre-fetches the library and leading thumbnails in the background when access is already granted.
	/// Never prompts for authorization.
	func warmIfAuthorized(thumbnailPixels: CGFloat) {
		let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
		let auth = PhotoAuthState(status)
		guard auth.showsGrid else { return }

		let action: (existing: PhotoAssetList?, startGeneration: UInt64?) = withStateLock {
			if let existing = cachedAssets, cachedAuthState == auth {
				return (existing, nil)
			}
			if inFlightAuthState == auth {
				return (nil, nil)
			}
			generation &+= 1
			inFlightGeneration = generation
			inFlightAuthState = auth
			return (nil, generation)
		}

		if let existing = action.existing {
			thumbnails.prewarmLeading(from: existing, pixels: thumbnailPixels)
		} else if let fetchGen = action.startGeneration {
			fetchQueue.async { [weak self] in
				self?.performBackgroundFetch(fetchGeneration: fetchGen, auth: auth, prewarmPixels: thumbnailPixels)
			}
		}
	}

	/// Returns the already-warmed auth state and asset list without blocking, if they match current authorization.
	func cachedSnapshot() -> Snapshot? {
		let currentAuth = PhotoAuthState(PHPhotoLibrary.authorizationStatus(for: .readWrite))
		guard currentAuth.showsGrid else { return nil }
		return withStateLock {
			guard cachedAuthState == currentAuth, let assets = cachedAssets else { return nil }
			return (currentAuth, assets)
		}
	}

	/// Returns the current snapshot for `status`, awaiting an off-main-thread fetch when needed.
	/// Waiter registration and fetch selection happen atomically under the state lock so no continuation can strand.
	func loadLibrary(for status: PHAuthorizationStatus, prewarmPixels: CGFloat = 0) async -> Snapshot {
		let auth = PhotoAuthState(status)
		guard auth.showsGrid else {
			let cleared = clearCachedAssets(auth: auth)
			return cleared
		}

		return await withCheckedContinuation { continuation in
			let fetchToStart: UInt64? = withStateLock {
				if let assets = cachedAssets, cachedAuthState == auth {
					continuation.resume(returning: (auth, assets))
					return nil
				}
				if let activeGen = inFlightGeneration, inFlightAuthState == auth {
					pendingContinuations.append((activeGen, continuation))
					return nil
				}
				generation &+= 1
				let newGen = generation
				inFlightGeneration = newGen
				inFlightAuthState = auth
				pendingContinuations.append((newGen, continuation))
				return newGen
			}
			if let fetchGen = fetchToStart {
				fetchQueue.async { [weak self] in
					self?.performBackgroundFetch(fetchGeneration: fetchGen, auth: auth, prewarmPixels: prewarmPixels)
				}
			}
		}
	}

	func addChangeListener(_ listener: @escaping @MainActor @Sendable (Snapshot) -> Void) -> UUID {
		let token = UUID()
		withStateLock { changeListeners[token] = listener }
		return token
	}

	func removeChangeListener(_ token: UUID) {
		withStateLock { _ = changeListeners.removeValue(forKey: token) }
	}

	// MARK: - Private

	private func withStateLock<T>(_ body: () -> T) -> T {
		stateLock.lock()
		defer { stateLock.unlock() }
		return body()
	}

	private func clearCachedAssets(auth: PhotoAuthState) -> Snapshot {
		let snapshot: Snapshot = (auth, PhotoAssetList())
		let drained: [CheckedContinuation<Snapshot, Never>] = withStateLock {
			generation &+= 1
			cachedAuthState = auth
			cachedAssets = snapshot.assets
			inFlightGeneration = nil
			inFlightAuthState = nil
			let waiting = pendingContinuations.map(\.continuation)
			pendingContinuations.removeAll()
			return waiting
		}
		for continuation in drained {
			continuation.resume(returning: snapshot)
		}
		return snapshot
	}

	private func performBackgroundFetch(fetchGeneration: UInt64, auth: PhotoAuthState, prewarmPixels: CGFloat) {
		registerObserverIfNeeded()
		let list = executeFetch()
		let liveAuth = PhotoAuthState(PHPhotoLibrary.authorizationStatus(for: .readWrite))
		// Access changed between full and limited while fetching: the photos fetched no longer match it.
		if liveAuth != auth, liveAuth.showsGrid {
			if let restart = restartFetch(superseding: fetchGeneration, for: liveAuth) {
				fetchQueue.async { [weak self] in
					self?.performBackgroundFetch(fetchGeneration: restart, auth: liveAuth, prewarmPixels: prewarmPixels)
				}
				return
			}
		}
		let fetched: Snapshot = liveAuth.showsGrid ? (auth, list) : (liveAuth, PhotoAssetList())
		let settled = settle(fetchGeneration, with: fetched)
		for waiter in settled.waiters {
			waiter.continuation.resume(returning: waiter.snapshot)
		}
		guard let current = settled.current else { return }
		broadcast(current)
		if current.authState.showsGrid {
			thumbnails.prewarmLeading(from: current.assets, pixels: prewarmPixels)
			scheduleMaterialize(current.assets)
		}
	}

	/// Starts a new fetch in place of the current one and hands it that fetch's waiters; nil when this fetch is no
	/// longer the current one.
	private func restartFetch(superseding fetchGeneration: UInt64, for auth: PhotoAuthState) -> UInt64? {
		withStateLock {
			guard generation == fetchGeneration else { return nil }
			generation &+= 1
			inFlightGeneration = generation
			inFlightAuthState = auth
			for index in pendingContinuations.indices where pendingContinuations[index].generation == fetchGeneration {
				pendingContinuations[index].generation = generation
			}
			return generation
		}
	}

	/// Caches a finished fetch when it is still the current one and returns who to answer with what. The waiters of a
	/// superseded fetch move to the newer fetch, so none of them receives photos of a previous access level.
	private func settle(
		_ fetchGeneration: UInt64, with fetched: Snapshot
	) -> (waiters: [(continuation: CheckedContinuation<Snapshot, Never>, snapshot: Snapshot)], current: Snapshot?) {
		withStateLock {
			let matching = pendingContinuations.filter { $0.generation == fetchGeneration }.map(\.continuation)
			pendingContinuations.removeAll { $0.generation == fetchGeneration }
			if inFlightGeneration == fetchGeneration {
				inFlightGeneration = nil
				inFlightAuthState = nil
			}
			guard generation == fetchGeneration else {
				if let newer = inFlightGeneration {
					pendingContinuations.append(contentsOf: matching.map { (newer, $0) })
					return ([], nil)
				}
				let cached: Snapshot = (cachedAuthState ?? fetched.authState, cachedAssets ?? PhotoAssetList())
				return (matching.map { ($0, cached) }, nil)
			}
			cachedAuthState = fetched.authState
			cachedAssets = fetched.assets
			return (matching.map { ($0, fetched) }, fetched)
		}
	}

	private func executeFetch() -> PhotoAssetList {
		let options = PHFetchOptions()
		options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
		return PhotoAssetList(PHAsset.fetchAssets(with: .image, options: options))
	}

	private func registerObserverIfNeeded() {
		let needsRegister = withStateLock { () -> Bool in
			guard !isRegistered else { return false }
			isRegistered = true
			return true
		}
		if needsRegister {
			PHPhotoLibrary.shared().register(self)
		}
	}
}

// MARK: - Library changes and memory

extension PhotoLibraryWarmStore {
	private func handleLibraryChange(_ change: PHChange) {
		let liveAuth = PhotoAuthState(PHPhotoLibrary.authorizationStatus(for: .readWrite))
		let decision: (updated: Snapshot?, reloadGen: UInt64?) = withStateLock {
			guard liveAuth.showsGrid else {
				generation &+= 1
				cachedAuthState = liveAuth
				cachedAssets = PhotoAssetList()
				inFlightGeneration = nil
				inFlightAuthState = nil
				return ((liveAuth, PhotoAssetList()), nil)
			}
			// Nothing kept yet, or let go under memory pressure: the next opening fetches the library as it is then.
			guard let cachedAuth = cachedAuthState else { return (nil, nil) }
			if cachedAuth != liveAuth {
				generation &+= 1
				let newGen = generation
				inFlightGeneration = newGen
				inFlightAuthState = liveAuth
				return (nil, newGen)
			}
			if let current = cachedAssets, let nextAssets = current.applying(change) {
				cachedAssets = nextAssets
				return ((liveAuth, nextAssets), nil)
			}
			return (nil, nil)
		}

		if let snapshot = decision.updated {
			if snapshot.authState.showsGrid {
				scheduleMaterialize(snapshot.assets)
			}
			broadcast(snapshot)
		} else if let reloadGen = decision.reloadGen {
			performBackgroundFetch(fetchGeneration: reloadGen, auth: liveAuth, prewarmPixels: 0)
		}
	}

	private func broadcast(_ snapshot: Snapshot) {
		let listeners = withStateLock { Array(changeListeners.values) }
		guard !listeners.isEmpty else { return }
		DispatchQueue.main.async {
			MainActor.assumeIsolated {
				for listener in listeners {
					listener(snapshot)
				}
			}
		}
	}

	/// Builds the photos' values in the background, skipping a snapshot that a newer library change already replaced.
	private func scheduleMaterialize(_ list: PhotoAssetList) {
		materializeQueue.async { [weak self] in
			list.materializeInBackground {
				guard let self else { return false }
				return self.withStateLock { self.cachedAssets?.isSameSnapshot(as: list) ?? false }
			}
		}
	}

	/// Under memory pressure a closed picker's photos are let go, and a prewarm fetch still running is dropped when it
	/// lands; the next opening fetches them again off the main thread. An open or opening picker keeps them, since its
	/// library changes arrive through this snapshot.
	private func releaseSnapshotIfUnused() {
		withStateLock {
			guard changeListeners.isEmpty, pendingContinuations.isEmpty else { return }
			generation &+= 1
			inFlightGeneration = nil
			inFlightAuthState = nil
			cachedAuthState = nil
			cachedAssets = nil
		}
	}
}

extension PhotoLibraryWarmStore: PHPhotoLibraryChangeObserver {
	nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
		// Serial `fetchQueue` keeps library deltas strictly in order and applies them even when no grid is open.
		fetchQueue.async { [weak self] in
			self?.handleLibraryChange(changeInstance)
		}
	}
}

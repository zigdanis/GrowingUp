import Foundation
import Photos

/// Thread-safe handle connecting a photo cell to an off-main-thread PhotoKit thumbnail request.
/// Cancelling before the background queue issues `requestImage` skips the PhotoKit XPC call entirely.
final class PhotoThumbnailRequestToken: @unchecked Sendable {
	private let lock = NSLock()
	private var requestID: PHImageRequestID = PHInvalidImageRequestID
	private var cancelled = false

	var isCancelled: Bool {
		lock.lock()
		defer { lock.unlock() }
		return cancelled
	}

	/// Stores the PhotoKit request ID if still active; returns `false` if already cancelled so the caller can
	/// immediately cancel the newly created request.
	func attach(_ id: PHImageRequestID) -> Bool {
		lock.lock()
		defer { lock.unlock() }
		if cancelled { return false }
		requestID = id
		return true
	}

	/// Marks the token cancelled and returns the PhotoKit request ID to cancel, if one was already issued.
	func markCancelled() -> PHImageRequestID? {
		lock.lock()
		defer { lock.unlock() }
		guard !cancelled else { return nil }
		cancelled = true
		let current = requestID
		requestID = PHInvalidImageRequestID
		return current == PHInvalidImageRequestID ? nil : current
	}
}

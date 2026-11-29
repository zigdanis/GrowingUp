import Foundation

/// Where a library photo's data load stands, shared between its completion and a cancellation that may race it.
struct LibraryPhotoLoad: @unchecked Sendable {
	var continuation: CheckedContinuation<Data, Error>?
	var progress: Progress?
	var isCancelled = false
}

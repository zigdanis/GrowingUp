import Core
import Foundation
import UniformTypeIdentifiers
import os

/// A photo the system picker returned, decoded only when `load` runs, so a batch can be imported one photo at a time.
struct LibraryPhoto: Sendable {
	let load: @Sendable () async throws -> PickedPhoto

	/// The photo behind a picker result: its data decoded as the app's working image, dated by its EXIF capture date.
	init(provider: NSItemProvider) {
		// `NSItemProvider` is not marked Sendable. The closure only asks it once for its data, which it delivers on its
		// own queue.
		nonisolated(unsafe) let provider = provider
		load = {
			let data = try await Self.data(of: provider)
			let image = try await WorkingImage.decode(data)
			return PickedPhoto(image: image, takenDay: PhotoCaptureDate.extractDay(from: data), dateSource: .exif)
		}
	}

	init(load: @escaping @Sendable () async throws -> PickedPhoto) {
		self.load = load
	}

	/// The photo's data, downloaded from iCloud when need be. Cancelling the task cancels the download and ends the wait
	/// at once, whether or not the provider ever answers; its late answer is then ignored.
	static func data(of provider: NSItemProvider) async throws -> Data {
		let loading = OSAllocatedUnfairLock<LibraryPhotoLoad>(initialState: LibraryPhotoLoad())
		return try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				let isCancelled = loading.withLock { state in
					state.continuation = continuation
					return state.isCancelled
				}
				guard !isCancelled else {
					Self.finish(loading, with: .failure(CancellationError()))
					return
				}
				let progress = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
					Self.finish(loading, with: data.map(Result.success) ?? .failure(error ?? CocoaError(.fileReadUnknown)))
				}
				let cancelledMeanwhile = loading.withLock { state in
					state.progress = progress
					return state.isCancelled
				}
				if cancelledMeanwhile { progress.cancel() }
			}
		} onCancel: {
			let progress = loading.withLock { state in
				state.isCancelled = true
				return state.progress
			}
			progress?.cancel()
			finish(loading, with: .failure(CancellationError()))
		}
	}

	/// Resumes the wait with the first outcome only.
	private static func finish(_ loading: OSAllocatedUnfairLock<LibraryPhotoLoad>, with result: Result<Data, Error>) {
		let continuation = loading.withLock { state in
			defer { state.continuation = nil }
			return state.continuation
		}
		continuation?.resume(with: result)
	}
}

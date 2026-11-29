import Core
import Foundation
import UniformTypeIdentifiers

/// A photo the system picker returned, loaded only when it is needed: a batch of them is imported one at a time, so a
/// picked photo's pixels are never all held at once.
struct LibraryPhoto: Identifiable, Sendable {
	let id = UUID()
	let load: @Sendable () async throws -> PickedPhoto

	/// The photo behind a picker result: its data decoded as the app's working image, dated by its EXIF capture date.
	init(provider: NSItemProvider) {
		// The picker's item provider loads its data on its own queue and is safe to use from any thread.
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

	private static func data(of provider: NSItemProvider) async throws -> Data {
		try await withCheckedThrowingContinuation { continuation in
			_ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
				if let data {
					continuation.resume(returning: data)
				} else {
					continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
				}
			}
		}
	}
}

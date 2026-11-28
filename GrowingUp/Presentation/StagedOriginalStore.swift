import Core
import Foundation
import UIKit

/// The newly picked originals of one editing session, written to a temporary folder of their own as the image store
/// would write them, so a timeline of many new photos keeps each original on disk rather than in memory until the draft
/// is saved, when the image store copies the file in, or dropped. The folder goes with the session.
final class StagedOriginalStore: @unchecked Sendable {
	private static let queue = DispatchQueue(label: "pro.ziganshin.GrowingUp.staged-originals", qos: .utility)
	let directory: URL

	init(parent: URL = FileManager.default.temporaryDirectory) {
		directory = parent.appendingPathComponent("StagedOriginals-\(UUID().uuidString)", isDirectory: true)
	}

	deinit {
		try? FileManager.default.removeItem(at: directory)
	}

	/// Encodes `image` as the original `id` and writes it, off the main actor; the file's URL, which
	/// `PersonImage.stagedOriginalURL` keeps.
	func stage(_ image: UIImage, id: UUID) async throws -> URL {
		let directory = directory
		return try await withCheckedThrowingContinuation { continuation in
			Self.queue.async {
				do {
					let file = try OriginalPhotoFile.encode(PersonImage(id: id, uiImage: image))
					try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
					let url = directory.appendingPathComponent(file.name)
					try file.data.write(to: url, options: .atomic)
					continuation.resume(returning: url)
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}
}

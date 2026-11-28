import Disk
import Foundation

public final class DiskImageStore: @unchecked Sendable, ImageStore {
	private static let queue = DispatchQueue(label: "com.zigdanis.GrowingUp.image-store", qos: .utility)
	private let directory = Disk.Directory.sharedContainer(appGroupName: Constants.appGroupId)

	public init() {}

	public func save(_ image: PersonImage) async throws {
		guard let uiImage = image.uiImage else { throw CoreError.missingValue }
		try await withCheckedThrowingContinuation { continuation in
			Self.queue.async {
				do {
					try Disk.save(uiImage, to: self.directory, as: image.cachingKey)
					DispatchQueue.main.sync {
						ImagesCache.memoryCache.setValue(
							uiImage,
							forKey: image.cachingKey,
							expires: Date().addingTimeInterval(200))
					}
					continuation.resume()
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}

	/// Writes the original without keeping it in the memory cache: at up to 4096 pixels a side it is far larger than a
	/// picture, and only framing a picture reads it again. An original staged in a file is copied as it is, already
	/// encoded, even while its pixels are still in memory, so it is never encoded a second time to be saved; should the
	/// staged file be gone, pixels still in memory are encoded instead.
	public func saveOriginal(_ image: PersonImage) async throws {
		try await withCheckedThrowingContinuation { continuation in
			Self.queue.async {
				do {
					let file = try Self.originalFile(of: image)
					try Disk.save(file.data, to: self.directory, as: file.name)
					continuation.resume()
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}

	/// The file `image` saves as: its staged file as it is, else its pixels encoded, as when the staged file is gone.
	static func originalFile(of image: PersonImage) throws -> (name: String, data: Data) {
		guard image.stagedOriginalURL != nil else { return try OriginalPhotoFile.encode(image) }
		do {
			return try OriginalPhotoFile.staged(image)
		} catch {
			guard image.uiImage != nil else { throw error }
			return try OriginalPhotoFile.encode(image)
		}
	}

	public func contains(_ image: PersonImage) async -> Bool {
		await withCheckedContinuation { continuation in
			Self.queue.async {
				continuation.resume(returning: image.storedCachingKeys.contains { Disk.exists($0, in: self.directory) })
			}
		}
	}

	public func delete(_ image: PersonImage) async throws {
		try await withCheckedThrowingContinuation { continuation in
			Self.queue.async {
				DispatchQueue.main.sync {
					ImagesCache.memoryCache.removeValue(forKey: image.cachingKey)
				}
				do {
					for key in image.storedCachingKeys where Disk.exists(key, in: self.directory) {
						try Disk.remove(key, from: self.directory)
					}
					ThumbnailCache.shared.remove(image.id)
					continuation.resume()
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}
}

import Photos

/// A photo-library asset that exists without a photo library.
final class LibraryAssetStub: PHAsset, @unchecked Sendable {
	override var localIdentifier: String { "stub" }
}

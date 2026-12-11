import Photos
import UIKit

/// Reusable UIKit photo grid cell: single opaque `UIImageView`, zero SwiftUI diffing, generation-guarded
/// off-main-thread thumbnail loading, and sharp-thumbnail preservation across resizes.
final class PhotoGridCollectionCell: UICollectionViewCell {
	static let reuseIdentifier = "PhotoGridCollectionCell"

	private let imageView: UIImageView = {
		let view = UIImageView()
		view.contentMode = .scaleAspectFill
		view.clipsToBounds = true
		view.isOpaque = true
		view.backgroundColor = .secondarySystemBackground
		view.isAccessibilityElement = true
		view.accessibilityTraits = .button
		view.accessibilityLabel = String(localized: "Photo")
		view.accessibilityIdentifier = "photo.thumbnail"
		return view
	}()

	private var currentAsset: PhotoAsset?
	private var currentPixels: CGFloat = 0
	private var sharpRevision: String?
	private var sharpPixels: CGFloat = 0
	private var requestGeneration: UInt64 = 0
	private var requestToken: PhotoThumbnailRequestToken?
	private weak var loader: PhotoThumbnailLoader?

	override init(frame: CGRect) {
		super.init(frame: frame)
		contentView.backgroundColor = .secondarySystemBackground
		contentView.addSubview(imageView)
		imageView.frame = contentView.bounds
		imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func prepareForReuse() {
		super.prepareForReuse()
		cancelRequest()
		currentAsset = nil
		currentPixels = 0
		sharpRevision = nil
		sharpPixels = 0
		imageView.image = nil
	}

	/// Stops the current request; whatever it still delivers is ignored.
	func cancelRequest() {
		requestGeneration &+= 1
		if let token = requestToken {
			loader?.cancel(token)
			requestToken = nil
		}
	}

	/// Called as UIKit shows the cell again, maybe after its request was cancelled off screen or the grid was resized
	/// while it was prepared: restarts an unfinished load at the grid's current size.
	func willDisplay(pixels: CGFloat) {
		guard let asset = currentAsset, let loader else { return }
		if abs(pixels - currentPixels) >= 0.5 {
			configure(with: asset, pixels: pixels, loader: loader)
			return
		}
		guard requestToken == nil, !(sharpRevision == asset.thumbnailKey && abs(sharpPixels - pixels) < 0.5) else { return }
		startRequest(for: asset, pixels: pixels, loader: loader)
	}

	func configure(with asset: PhotoAsset, pixels: CGFloat, loader: PhotoThumbnailLoader) {
		cancelRequest()
		self.loader = loader
		let samePhoto = currentAsset?.id == asset.id
		let alreadyShowingSharpForRevision = samePhoto && sharpRevision == asset.thumbnailKey && imageView.image != nil
		currentAsset = asset
		currentPixels = pixels
		if !samePhoto {
			sharpRevision = nil
			sharpPixels = 0
		}

		if let sharp = loader.sharpThumbnail(for: asset, pixels: pixels) {
			imageView.image = sharp
			sharpRevision = asset.thumbnailKey
			sharpPixels = pixels
			return
		}

		// Keep an already-shown sharp thumbnail of this same revision while resizing instead of swapping in a blurry one.
		if !alreadyShowingSharpForRevision {
			if let fallback = loader.shownThumbnail(for: asset, pixels: pixels) {
				imageView.image = fallback
			} else if !samePhoto {
				imageView.image = nil
			}
		}

		startRequest(for: asset, pixels: pixels, loader: loader)
	}

	private func startRequest(for asset: PhotoAsset, pixels: CGFloat, loader: PhotoThumbnailLoader) {
		let expectedGeneration = requestGeneration
		let revision = asset.thumbnailKey
		requestToken = loader.requestThumbnail(for: asset, pixels: pixels) { [weak self] image, isSharp, isFinal in
			DispatchQueue.main.async {
				// A reconfigured or reused cell ignores what its earlier request delivers.
				guard let self, self.requestGeneration == expectedGeneration else { return }
				// After a resize, the sharp image already shown stays until the sharp one at the new size arrives.
				if let image, isSharp || self.sharpRevision != revision {
					self.imageView.image = image
					if isSharp {
						self.sharpRevision = revision
						self.sharpPixels = pixels
					}
				}
				if isFinal { self.requestToken = nil }
			}
		}
	}
}

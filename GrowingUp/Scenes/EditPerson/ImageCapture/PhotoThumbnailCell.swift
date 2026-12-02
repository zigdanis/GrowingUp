//
//  PhotoThumbnailCell.swift
//  GrowingUp
//
//  One square cell in the photo grid. Takes only what it renders (its asset),
//  loads its own thumbnail, and reports taps upward.
//

import SwiftUI

struct PhotoThumbnailCell: View {
	let asset: PhotoAsset
	let side: CGFloat
	let viewModel: PhotoGridViewModel
	let onTap: () -> Void

	@Environment(\.displayScale)
	private var displayScale
	/// The latest delivered thumbnail and, when it is sharp, the photo revision it shows.
	@State private var loaded: (image: UIImage, sharpRevision: String?)?

	var body: some View {
		Button(action: onTap) {
			ZStack {
				Color(.secondarySystemBackground)
				if let image = shownImage {
					Image(uiImage: image)
						.resizable()
						.scaledToFill()
				}
			}
			.frame(width: side, height: side)
			.clipped()
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text("Photo"))
		.accessibilityIdentifier("photo.thumbnail")
		.task(id: "\(asset.thumbnailKey) \(pixels)") {
			for await thumbnail in viewModel.thumbnails(for: asset, pixels: pixels) {
				guard !Task.isCancelled else { break }
				// After a resize, the sharp image already shown stays until the sharp one at the new size arrives.
				if thumbnail.isSharp || loaded?.sharpRevision != asset.thumbnailKey {
					loaded = (thumbnail.image, thumbnail.isSharp ? asset.thumbnailKey : nil)
				}
			}
		}
	}

	private var pixels: CGFloat { side * displayScale }

	private var shownImage: UIImage? {
		loaded?.image ?? viewModel.shownThumbnail(for: asset, pixels: pixels)
	}
}

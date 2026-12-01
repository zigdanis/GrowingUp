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
	/// The latest thumbnail with the photo it shows, so a cell moved to another photo never shows the previous one.
	@State private var loaded: (key: String, image: UIImage)?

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
		.task(id: "\(asset.thumbnailKey) \(side * displayScale)") {
			let pixels = side * displayScale
			for await thumbnail in viewModel.thumbnails(for: asset, targetSize: CGSize(width: pixels, height: pixels)) {
				guard !Task.isCancelled else { break }
				loaded = (asset.thumbnailKey, thumbnail)
			}
		}
	}

	private var shownImage: UIImage? {
		if let loaded, loaded.key == asset.thumbnailKey { return loaded.image }
		return viewModel.shownThumbnail(for: asset)
	}
}

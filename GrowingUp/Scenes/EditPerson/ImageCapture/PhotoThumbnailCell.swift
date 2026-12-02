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
	@State private var loaded: UIImage?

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
				loaded = thumbnail
			}
		}
	}

	private var pixels: CGFloat { side * displayScale }

	private var shownImage: UIImage? {
		loaded ?? viewModel.shownThumbnail(for: asset, pixels: pixels)
	}
}

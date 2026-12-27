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
	@State private var image: UIImage?

	var body: some View {
		Button(action: onTap) {
			ZStack {
				Color(.secondarySystemBackground)
				if let image {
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
		.task(id: asset.id) {
			let pixels = side * displayScale
			let targetSize = CGSize(width: pixels, height: pixels)
			for await thumbnail in viewModel.thumbnails(for: asset, targetSize: targetSize) {
				// A cell back on screen keeps its image until a sharp one arrives.
				if image == nil || !thumbnail.isDegraded { image = thumbnail.image }
			}
		}
	}
}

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
	/// The photo `image` shows, so a cell reused for another photo never shows the previous one.
	@State private var imageAssetID: String?

	var body: some View {
		Button(action: onTap) {
			ZStack {
				Color(.secondarySystemBackground)
				if let image, imageAssetID == asset.id {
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
			for await thumbnail in viewModel.thumbnails(for: asset, targetSize: CGSize(width: pixels, height: pixels)) {
				image = thumbnail
				imageAssetID = asset.id
			}
		}
	}
}

import SwiftUI

/// Bridges `PhotoGridCollectionViewController` into SwiftUI's `PhotoGridView`.
struct PhotoGridCollectionRepresentable: UIViewControllerRepresentable {
	let assets: PhotoAssetList
	let loader: PhotoThumbnailLoader
	let onSelect: (PhotoAsset) -> Void

	func makeUIViewController(context: Context) -> PhotoGridCollectionViewController {
		let controller = PhotoGridCollectionViewController(loader: loader, onSelect: onSelect)
		controller.update(assets: assets)
		return controller
	}

	func updateUIViewController(_ uiViewController: PhotoGridCollectionViewController, context: Context) {
		uiViewController.update(assets: assets)
	}
}

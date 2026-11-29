import PhotosUI
import SwiftUI

/// The system photo picker. Up to `selectionLimit` photos can be picked, in an order the picker numbers.
struct SystemPhotoPicker: UIViewControllerRepresentable {
	let selectionLimit: Int
	let onPicked: (PickedPhoto) -> Void
	let onPickedSeveral: ([LibraryPhoto]) -> Void
	let onCancel: () -> Void

	func makeCoordinator() -> SystemPhotoPickerCoordinator {
		SystemPhotoPickerCoordinator(onPicked: onPicked, onPickedSeveral: onPickedSeveral, onCancel: onCancel)
	}

	func makeUIViewController(context: Context) -> PHPickerViewController {
		var configuration = PHPickerConfiguration(photoLibrary: .shared())
		configuration.filter = .images
		configuration.selectionLimit = max(1, selectionLimit)
		configuration.selection = .ordered
		let picker = PHPickerViewController(configuration: configuration)
		picker.delegate = context.coordinator
		return picker
	}

	func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
}

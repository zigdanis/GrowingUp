import Core
import PhotosUI

final class SystemPhotoPickerCoordinator: NSObject, PHPickerViewControllerDelegate {
	let onPicked: (PickedPhoto) -> Void
	let onPickedSeveral: ([LibraryPhoto]) -> Void
	let onCancel: () -> Void
	private var isLoading = false
	private var isFinished = false

	init(onPicked: @escaping (PickedPhoto) -> Void, onPickedSeveral: @escaping ([LibraryPhoto]) -> Void, onCancel: @escaping () -> Void) {
		self.onPicked = onPicked
		self.onPickedSeveral = onPickedSeveral
		self.onCancel = onCancel
	}

	/// One photo loads here, under a spinner, and goes on to be framed; several go back unloaded, to be imported one at a
	/// time once the picker has closed.
	func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
		guard results.count < 2 else {
			finish { self.onPickedSeveral(results.map { LibraryPhoto(provider: $0.itemProvider) }) }
			return
		}
		guard let provider = results.first?.itemProvider else {
			finish(onCancel)
			return
		}
		// One photo at a time; another tap while it loads is ignored.
		guard !isLoading else { return }
		isLoading = true
		showLoading(over: picker)
		let photo = LibraryPhoto(provider: provider)
		Task { @MainActor in
			if let picked = try? await photo.load() {
				self.finish { self.onPicked(picked) }
			} else {
				self.finish(self.onCancel)
			}
		}
	}

	/// Reports only the first outcome, so a photo that finishes loading after Cancel is dropped.
	private func finish(_ report: () -> Void) {
		guard !isFinished else { return }
		isFinished = true
		report()
	}

	/// A spinner over the picker while the picked photo loads and decodes. Touches still reach the picker, so Cancel
	/// keeps working; dismissing the picker removes the spinner.
	private func showLoading(over picker: PHPickerViewController) {
		let spinner = UIActivityIndicatorView(style: .large)
		spinner.frame = picker.view.bounds
		spinner.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		spinner.backgroundColor = UIColor.black.withAlphaComponent(0.25)
		spinner.color = .white
		spinner.isUserInteractionEnabled = false
		spinner.startAnimating()
		picker.view.addSubview(spinner)
	}
}

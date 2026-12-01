import Core
import PhotosUI

final class SystemPhotoPickerCoordinator: NSObject, PHPickerViewControllerDelegate {
	let onFinish: (SystemPickerResult) -> Void
	private var loading: Task<Void, Never>?
	private var isFinished = false

	init(onFinish: @escaping (SystemPickerResult) -> Void) {
		self.onFinish = onFinish
	}

	deinit {
		loading?.cancel()
	}

	/// One photo loads here, under a spinner, and goes on to be framed; several go back unloaded, to be imported one at a
	/// time once the picker has closed.
	func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
		guard let provider = results.first?.itemProvider else {
			// Cancel also stops a photo still loading.
			loading?.cancel()
			finish(.cancelled)
			return
		}
		// While one photo loads, another confirmation is ignored; Cancel still works.
		guard loading == nil else { return }
		guard results.count == 1 else {
			finish(.photos(results.map { LibraryPhoto(provider: $0.itemProvider) }))
			return
		}
		showLoading(over: picker)
		let photo = LibraryPhoto(provider: provider)
		loading = Task { @MainActor [weak self] in
			let picked = try? await photo.load()
			self?.finish(picked.map(SystemPickerResult.photo) ?? .cancelled)
		}
	}

	/// Reports only the first outcome, so a photo that finishes loading after Cancel is dropped.
	private func finish(_ result: SystemPickerResult) {
		guard !isFinished else { return }
		isFinished = true
		onFinish(result)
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

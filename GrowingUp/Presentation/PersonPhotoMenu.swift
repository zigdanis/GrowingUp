import Core
import SwiftUI

struct PersonPhotoMenu<MenuLabel: View>: View {
	let mode: PersonEditModePresenter
	@Binding var photoRequest: PhotoRequest?
	@ViewBuilder let label: () -> MenuLabel
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		Menu {
			Button("Photos", systemImage: "photo") { request(.photos) }
				.disabled(!presenter.canAddPhoto)
				.accessibilityIdentifier("photo.source.photos")
			Button("Camera", systemImage: "camera") { request(.camera) }
				.disabled(!presenter.canAddPhoto)
				.accessibilityIdentifier("photo.source.camera")
			if !presenter.canAddPhoto {
				Text("Up to \(Constants.photosPerPersonLimit) photos per person")
			}
			if hasPhoto {
				Button(presenter.selectedPhoto != nil ? "Remove this photo" : "Remove", systemImage: "trash", role: .destructive) {
					mode.removeSelectedPhoto()
					haptics.play(.photoRemoved)
				}
				.accessibilityIdentifier("photo.source.remove")
			}
		} label: {
			label()
		}
		.accessibilityLabel(hasPhoto ? Text("Add photo") : Text("Add a photo"))
		.accessibilityIdentifier("editor.appPhoto")
	}

	private var presenter: PersonEditorPresenter { mode.editor }

	private var hasPhoto: Bool { presenter.appImage != nil || presenter.widgetImage != nil }

	private func request(_ source: ImageCaptureSource) {
		Task {
			await mode.prepareToAddPhoto()
			photoRequest = PhotoRequest(source: source)
		}
	}
}

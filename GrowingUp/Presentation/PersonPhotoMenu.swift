import Core
import SwiftUI

/// The photo menu: Photos and Camera add a photo to the timeline, up to `Constants.photosPerPersonLimit`, and Remove takes
/// out the photo being framed. A widget picture alone, which the person's page shows in place of a main photo, counts as
/// their photo here too.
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
			if presenter.selectedPhoto != nil {
				Button("Remove this photo", systemImage: "trash", role: .destructive) {
					mode.removeSelectedPhoto()
					haptics.play(.photoRemoved)
				}
				.accessibilityIdentifier("photo.source.remove")
			} else if hasPhoto {
				Button("Remove", systemImage: "trash", role: .destructive) {
					mode.removeSelectedPhoto()
					haptics.play(.photoRemoved)
				}
				.accessibilityIdentifier("photo.source.remove")
			}
		} label: {
			label()
		}
		// Photos and Camera add to the timeline rather than replace the photo shown.
		.accessibilityLabel(hasPhoto ? Text("Add photo") : Text("Add a photo"))
		.accessibilityIdentifier("editor.appPhoto")
	}

	private var presenter: PersonEditorPresenter { mode.editor }

	private var hasPhoto: Bool { presenter.appImage != nil || presenter.widgetImage != nil }

	/// Keeps the framing of the photo shown now, then opens the photo flow.
	private func request(_ source: ImageCaptureSource) {
		Task {
			await mode.prepareToAddPhoto()
			photoRequest = PhotoRequest(source: source)
		}
	}
}

import Core
import SwiftUI

struct ImageCaptureFlowView: View {
	let cropShape: CropShape
	let previewImages: [UIImage]?
	/// How many photos the system picker lets through at once.
	let selectionLimit: Int
	/// Gets the picked photo whole, with the region framed for the slot and the picture rendered from it.
	let onComplete: (FramedPhoto) -> Void
	/// Gets several photos picked at once, still to be loaded, once the picker has closed.
	let onImport: ([LibraryPhoto]) -> Void
	let onCancel: () -> Void
	@Environment(\.scenePhase)
	private var scenePhase
	@State private var coordinator: ImageCaptureCoordinator
	@State private var cameraModel = CameraSourceModel()

	init(
		source: ImageCaptureSource, previewImages: [UIImage]? = nil, selectionLimit: Int, cropShape: CropShape,
		onComplete: @escaping (FramedPhoto) -> Void, onImport: @escaping ([LibraryPhoto]) -> Void,
		onCancel: @escaping () -> Void
	) {
		self.cropShape = cropShape
		self.previewImages = previewImages
		self.selectionLimit = selectionLimit
		self.onComplete = onComplete
		self.onImport = onImport
		self.onCancel = onCancel
		let initialStage: ImageCaptureStage = source == .camera ? .camera : .photoPreview
		_coordinator = State(initialValue: ImageCaptureCoordinator(stage: initialStage))
	}

	var body: some View {
		@Bindable var coordinator = self.coordinator
		Group {
			switch coordinator.stage {
			case .camera:
				CameraSourceView(
					cameraModel: cameraModel, standIn: cameraStandIn,
					onCapture: { coordinator.selectedPhoto(PickedPhoto(image: $0, takenDay: .today(), dateSource: .manual), from: .camera) },
					onBack: goBack)
			case .photoPreview, .systemPhotoPicker:
				LightweightPhotoPreviewView(
					previewImages: previewImages, onPicked: { coordinator.selectedPhoto($0, from: .photoPreview) },
					onBack: goBack, onAllPhotos: coordinator.choseAllPhotos)
			}
		}
		.modifier(sheetSize)
		.onChange(of: scenePhase) { _, newPhase in
			guard newPhase == .active else { return }
			cameraModel.refresh()
		}
		.fullScreenCover(
			isPresented: $coordinator.isSystemPickerPresented,
			onDismiss: { if let photos = coordinator.pickerDismissed() { onImport(photos) } },
			content: {
				SystemPhotoPicker(selectionLimit: selectionLimit, onFinish: coordinator.pickerFinished)
					// The system picker lays out its own bars and insets; squeezed into the safe area it slides its albums
					// under its toolbar and cuts them off above the home indicator.
					.ignoresSafeArea()
			}
		)
		.fullScreenCover(
			item: $coordinator.imageToCrop,
			onDismiss: { if let framed = coordinator.cropDismissed() { onComplete(framed) } },
			content: { item in
				CropStep(
					image: item.image, shape: cropShape, onComplete: { coordinator.completedCrop(with: $0) },
					onCancel: coordinator.cancelledCrop)
			})
	}

	/// iPad shows the photos and the camera in a page-sized sheet; a phone's sheet opens the photos halfway and the
	/// camera in full.
	private var sheetSize: some ViewModifier {
		ImageCaptureSheetSize(isPage: UIDevice.current.userInterfaceIdiom == .pad, isCamera: coordinator.stage == .camera)
	}

	/// The last preview photo in place of the live camera, when a UI test asks for it, as the Simulator has no camera.
	private var cameraStandIn: UIImage? {
		#if DEBUG
			guard case .uiTest = AppLaunchMode.current,
				ProcessInfo.processInfo.environment["GROWINGUP_CAMERA_STAND_IN"] == "1"
			else { return nil }
			return previewImages?.last
		#else
			return nil
		#endif
	}

	/// Back from the camera or the photo preview closes the whole flow, back to the editor underneath.
	private func goBack() {
		if coordinator.wentBack() { onCancel() }
	}
}

#Preview("Camera") {
	ImageCaptureFlowView(
		source: .camera, selectionLimit: 1, cropShape: .rectangle, onComplete: { _ in }, onImport: { _ in }, onCancel: {})
}

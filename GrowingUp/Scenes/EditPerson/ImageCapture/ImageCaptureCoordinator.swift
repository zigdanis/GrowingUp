import Observation
import UIKit

@MainActor
@Observable
final class ImageCaptureCoordinator {
	private(set) var stage: ImageCaptureStage
	private var cropImage: IdentifiableImage?
	@ObservationIgnored private var selectionOrigin: ImageCaptureSelectionOrigin?
	@ObservationIgnored private var pendingSystemPickerPhoto: PickedPhoto?
	@ObservationIgnored private var pendingFramedPhoto: FramedPhoto?

	var imageToCrop: IdentifiableImage? {
		get { cropImage }
		set { if newValue == nil { cancelledCrop() } }
	}

	var isSystemPickerPresented: Bool {
		get { stage == .systemPhotoPicker }
		set { if !newValue, stage == .systemPhotoPicker { pickerFinished(with: nil) } }
	}

	init(stage: ImageCaptureStage) { self.stage = stage }
	func choseAllPhotos() { stage = .systemPhotoPicker }

	/// Steps back one level. Returns true when Back leaves the flow, from the camera or the photo preview it opened on.
	func wentBack() -> Bool {
		switch stage {
		case .camera, .photoPreview: return true
		case .systemPhotoPicker:
			stage = .photoPreview
			return false
		}
	}

	func pickerFinished(with photo: PickedPhoto?) {
		guard stage == .systemPhotoPicker else { return }
		pendingSystemPickerPhoto = photo
		stage = .photoPreview
	}

	func pickerDismissed() {
		guard let photo = pendingSystemPickerPhoto else { return }
		pendingSystemPickerPhoto = nil
		selectedPhoto(photo, from: .photoPreview)
	}

	func selectedPhoto(_ photo: PickedPhoto, from origin: ImageCaptureSelectionOrigin) {
		selectionOrigin = origin
		stage = origin == .camera ? .camera : .photoPreview
		cropImage = IdentifiableImage(image: photo.image, takenDay: photo.takenDay, dateSource: photo.dateSource)
	}

	func cancelledCrop() {
		guard let selectionOrigin else { return }
		cropImage = nil
		stage = selectionOrigin == .camera ? .camera : .photoPreview
		self.selectionOrigin = nil
	}

	/// Keeps the framed photo, with when the photo being framed was taken, for `cropDismissed()`.
	func completedCrop(with framed: FramedPhoto) {
		guard let picked = cropImage else { return }
		pendingFramedPhoto = framed.taken(on: picked.takenDay, source: picked.dateSource)
		cropImage = nil
		selectionOrigin = nil
	}

	func cropDismissed() -> FramedPhoto? {
		defer { pendingFramedPhoto = nil }
		return pendingFramedPhoto
	}
}

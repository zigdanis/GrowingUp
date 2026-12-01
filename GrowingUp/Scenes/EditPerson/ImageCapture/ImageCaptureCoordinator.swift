import Observation
import UIKit

@MainActor
@Observable
final class ImageCaptureCoordinator {
	private(set) var stage: ImageCaptureStage
	private var cropImage: PickedPhoto?
	@ObservationIgnored private var selectionOrigin: ImageCaptureSelectionOrigin?
	@ObservationIgnored private var pendingPickerResult: SystemPickerResult?
	@ObservationIgnored private var pendingFramedPhoto: FramedPhoto?

	var imageToCrop: PickedPhoto? {
		get { cropImage }
		set { if newValue == nil { cancelledCrop() } }
	}

	var isSystemPickerPresented: Bool {
		get { stage == .systemPhotoPicker }
		set { if !newValue, stage == .systemPhotoPicker { pickerFinished(.cancelled) } }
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

	/// Keeps the picker's result until the picker has closed; only its first result counts.
	func pickerFinished(_ result: SystemPickerResult) {
		guard stage == .systemPhotoPicker else { return }
		pendingPickerResult = result
		stage = .photoPreview
	}

	/// Acts on the result once the picker has closed, at most once: one photo opens for framing, while several skip
	/// framing and are returned for the parent to import.
	func pickerDismissed() -> [LibraryPhoto]? {
		defer { pendingPickerResult = nil }
		switch pendingPickerResult {
		case .photo(let photo):
			selectedPhoto(photo, from: .photoPreview)
			return nil
		case .photos(let photos):
			return photos
		case .cancelled, nil:
			return nil
		}
	}

	func selectedPhoto(_ photo: PickedPhoto, from origin: ImageCaptureSelectionOrigin) {
		selectionOrigin = origin
		stage = origin == .camera ? .camera : .photoPreview
		cropImage = photo
	}

	func cancelledCrop() {
		guard let selectionOrigin else { return }
		cropImage = nil
		stage = selectionOrigin == .camera ? .camera : .photoPreview
		self.selectionOrigin = nil
	}

	func completedCrop(with framed: FramedPhoto) {
		guard let picked = cropImage else { return }
		pendingFramedPhoto = framed.dated(like: picked)
		cropImage = nil
		selectionOrigin = nil
	}

	func cropDismissed() -> FramedPhoto? {
		defer { pendingFramedPhoto = nil }
		return pendingFramedPhoto
	}
}

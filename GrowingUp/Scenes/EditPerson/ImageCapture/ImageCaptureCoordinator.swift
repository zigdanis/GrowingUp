import Observation
import UIKit

@MainActor
@Observable
final class ImageCaptureCoordinator {
	private(set) var stage: ImageCaptureStage
	private var cropImage: PickedPhoto?
	@ObservationIgnored private var selectionOrigin: ImageCaptureSelectionOrigin?
	@ObservationIgnored private var pendingSystemPickerPhoto: PickedPhoto?
	@ObservationIgnored private var pendingImport: [LibraryPhoto]?
	@ObservationIgnored private var pendingFramedPhoto: FramedPhoto?

	var imageToCrop: PickedPhoto? {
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

	/// Several photos picked at once skip framing: they go to the parent as they are, once the picker has closed.
	func pickerFinished(importing photos: [LibraryPhoto]) {
		guard stage == .systemPhotoPicker else { return }
		pendingImport = photos
		stage = .photoPreview
	}

	/// Starts framing the one photo picked, or returns the several picked at once for the parent to import, at most once.
	@discardableResult
	func pickerDismissed() -> [LibraryPhoto]? {
		defer { pendingImport = nil }
		if let photo = pendingSystemPickerPhoto {
			pendingSystemPickerPhoto = nil
			selectedPhoto(photo, from: .photoPreview)
		}
		return pendingImport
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
		var framed = framed
		framed.takenDay = picked.takenDay
		framed.dateSource = picked.dateSource
		pendingFramedPhoto = framed
		cropImage = nil
		selectionOrigin = nil
	}

	func cropDismissed() -> FramedPhoto? {
		defer { pendingFramedPhoto = nil }
		return pendingFramedPhoto
	}
}

//
//  CameraSourceTests.swift
//  GrowingUpTests
//
//  Covers the pure logic of the inline camera source: auth-state mapping, the
//  flash-mode cycle, and the CameraSourceModel permission state machine driven
//  through its injectable status/request seams (no real AVFoundation prompt).
//  Also exercises photo selection and dismissal through the coordinator interface.
//

import AVFoundation
import Core
import UIKit
import XCTest

@testable import GrowingUp

@MainActor
final class CameraSourceTests: XCTestCase {

	func testSystemPickerStartsCropOnlyAfterDismissal() {
		let coordinator = ImageCaptureCoordinator(stage: .photoPreview)
		let image = UIImage()
		coordinator.choseAllPhotos()
		coordinator.pickerFinished(with: PickedPhoto(image: image))
		coordinator.pickerFinished(with: PickedPhoto(image: UIImage()))
		XCTAssertFalse(coordinator.isSystemPickerPresented)
		XCTAssertNil(coordinator.imageToCrop)

		coordinator.isSystemPickerPresented = false
		coordinator.pickerDismissed()
		XCTAssertTrue(coordinator.imageToCrop?.image === image)
		coordinator.pickerDismissed()
		XCTAssertTrue(coordinator.imageToCrop?.image === image)
	}

	func testSeveralPickedPhotosSkipCroppingAndAreHandedOffOnceAfterDismissal() {
		let coordinator = ImageCaptureCoordinator(stage: .photoPreview)
		let photos = [LibraryPhoto { PickedPhoto(image: UIImage()) }, LibraryPhoto { PickedPhoto(image: UIImage()) }]
		coordinator.choseAllPhotos()
		coordinator.pickerFinished(importing: photos)
		XCTAssertFalse(coordinator.isSystemPickerPresented)
		XCTAssertNil(coordinator.imageToCrop)

		let handedOff = coordinator.pickerDismissed()
		XCTAssertEqual(handedOff?.map(\.id), photos.map(\.id))
		XCTAssertNil(coordinator.imageToCrop, "Nothing opens for framing")
		XCTAssertEqual(coordinator.stage, .photoPreview)
		XCTAssertNil(coordinator.pickerDismissed())
	}

	func testCropResultIsHandedOffOnceAfterDismissal() {
		let coordinator = ImageCaptureCoordinator(stage: .photoPreview)
		let picked = UIImage()
		let croppedImage = UIImage()
		coordinator.choseAllPhotos()
		let takenDay = CalendarDay(year: 2023, month: 11, day: 14)
		coordinator.pickerFinished(with: PickedPhoto(image: picked, takenDay: takenDay, dateSource: .exif))
		coordinator.pickerDismissed()
		coordinator.completedCrop(with: FramedPhoto(source: picked, crop: .whole, picture: croppedImage))
		XCTAssertNil(coordinator.imageToCrop)

		coordinator.imageToCrop = nil
		coordinator.completedCrop(with: .whole(UIImage()))
		let handedOff = coordinator.cropDismissed()
		XCTAssertTrue(handedOff?.picture === croppedImage)
		XCTAssertTrue(handedOff?.source === picked, "The picked photo comes along whole")
		XCTAssertEqual(handedOff?.takenDay, takenDay, "When the photo was taken comes along too")
		XCTAssertEqual(handedOff?.dateSource, .exif)
		XCTAssertNil(coordinator.cropDismissed())
	}

	func testCancelledCropReturnsToItsSourceAndCanSelectAgain() {
		let sources: [(ImageCaptureSelectionOrigin, ImageCaptureStage)] = [(.camera, .camera), (.photoPreview, .photoPreview)]
		for (origin, stage) in sources {
			let coordinator = ImageCaptureCoordinator(stage: stage)
			let firstImage = UIImage()
			let nextImage = UIImage()
			coordinator.selectedPhoto(PickedPhoto(image: firstImage), from: origin)
			XCTAssertTrue(coordinator.imageToCrop?.image === firstImage)
			coordinator.cancelledCrop()
			coordinator.imageToCrop = nil
			XCTAssertEqual(coordinator.stage, stage)
			XCTAssertNil(coordinator.imageToCrop)
			XCTAssertNil(coordinator.cropDismissed())

			coordinator.selectedPhoto(PickedPhoto(image: nextImage), from: origin)
			XCTAssertTrue(coordinator.imageToCrop?.image === nextImage)
			coordinator.imageToCrop = nil
			XCTAssertEqual(coordinator.stage, stage)
			XCTAssertNil(coordinator.cropDismissed())
		}
	}

	func testBackFromTheCameraOrPhotoPreviewLeavesTheFlow() {
		for stage in [ImageCaptureStage.camera, .photoPreview] {
			let coordinator = ImageCaptureCoordinator(stage: stage)
			XCTAssertTrue(coordinator.wentBack())
			XCTAssertEqual(coordinator.stage, stage)
		}
	}

	func testBackFromTheSystemPickerReturnsToThePhotoPreview() {
		let coordinator = ImageCaptureCoordinator(stage: .photoPreview)
		coordinator.choseAllPhotos()
		XCTAssertFalse(coordinator.wentBack())
		XCTAssertEqual(coordinator.stage, .photoPreview)
		XCTAssertTrue(coordinator.wentBack())
	}

	func testSystemPickerCancellationDoesNotStartCrop() {
		let coordinator = ImageCaptureCoordinator(stage: .photoPreview)
		coordinator.choseAllPhotos()
		coordinator.isSystemPickerPresented = false
		coordinator.pickerFinished(with: nil)
		coordinator.pickerDismissed()
		XCTAssertEqual(coordinator.stage, .photoPreview)
		XCTAssertNil(coordinator.imageToCrop)
		XCTAssertNil(coordinator.cropDismissed())
	}

	// MARK: - AVAuthorizationStatus

	func test_AVAuthorizationStatus_isCameraAuthorizedOnlyWhenAuthorized() {
		XCTAssertTrue(AVAuthorizationStatus.authorized.isCameraAuthorized)
		XCTAssertFalse(AVAuthorizationStatus.notDetermined.isCameraAuthorized)
		XCTAssertFalse(AVAuthorizationStatus.denied.isCameraAuthorized)
		XCTAssertFalse(AVAuthorizationStatus.restricted.isCameraAuthorized)
	}

	// MARK: - CameraFlashMode

	func test_CameraFlashMode_cyclesOffAutoOn() {
		XCTAssertEqual(CameraFlashMode.off.next, .auto)
		XCTAssertEqual(CameraFlashMode.auto.next, .on)
		XCTAssertEqual(CameraFlashMode.on.next, .off)
	}

	func test_CameraFlashMode_hasDistinctSystemImages() {
		let images = Set(CameraFlashMode.allCases.map { $0.systemImage })
		XCTAssertEqual(images.count, CameraFlashMode.allCases.count)
	}

	// MARK: - CameraSourceModel

	func test_Model_initialState_reflectsCurrentStatus() {
		let model = CameraSourceModel(
			currentStatus: { .authorized },
			requestAccess: { true },
			hasCaptureDevice: { true }
		)
		XCTAssertEqual(model.authState, .authorized)
		XCTAssertNil(model.explainerConfig)
	}

	func test_Model_requestIfNeeded_grantsAccess() async {
		var status: AVAuthorizationStatus = .notDetermined
		let model = CameraSourceModel(
			currentStatus: { status },
			requestAccess: {
				status = .authorized
				return true
			}
		)
		XCTAssertEqual(model.authState, .notDetermined)
		await model.requestIfNeeded()
		XCTAssertEqual(model.authState, .authorized)
	}

	func test_Model_requestIfNeeded_deniesAccess() async {
		var status: AVAuthorizationStatus = .notDetermined
		let model = CameraSourceModel(
			currentStatus: { status },
			requestAccess: {
				status = .denied
				return false
			}
		)
		await model.requestIfNeeded()
		XCTAssertEqual(model.authState, .denied)
	}

	func test_Model_requestIfNeeded_isNoOpWhenTerminal() async {
		var requestCount = 0
		let model = CameraSourceModel(
			currentStatus: { .denied },
			requestAccess: {
				requestCount += 1
				return false
			}
		)
		await model.requestIfNeeded()
		XCTAssertEqual(requestCount, 0, "Must not re-prompt once a terminal state is reached")
	}

	func test_Model_explainerConfig_perState() {
		XCTAssertNil(CameraSourceModel(currentStatus: { .authorized }, hasCaptureDevice: { true }).explainerConfig)
		XCTAssertNotNil(CameraSourceModel(currentStatus: { .authorized }, hasCaptureDevice: { false }).explainerConfig)
		XCTAssertNotNil(CameraSourceModel(currentStatus: { .notDetermined }).explainerConfig)
		XCTAssertNotNil(CameraSourceModel(currentStatus: { .denied }).explainerConfig)
		XCTAssertNotNil(CameraSourceModel(currentStatus: { .restricted }).explainerConfig)
	}

	func test_Model_refresh_rereadsStatus() {
		var status: AVAuthorizationStatus = .notDetermined
		let model = CameraSourceModel(currentStatus: { status })
		status = .authorized
		model.refresh()
		XCTAssertEqual(model.authState, .authorized)
	}
}

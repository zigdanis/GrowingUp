//
//  CameraPreview.swift
//  GrowingUp
//
//  SwiftUI bridge for AVCaptureVideoPreviewLayer. A thin UIView whose backing
//  layer is the preview layer, so the live feed fills the view and resizes with
//  it. Mirrored for the front camera, as the saved photo is (see
//  `WorkingImage.decode`).
//

import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
	let session: AVCaptureSession
	/// When true (front camera), the preview is horizontally mirrored.
	let isMirrored: Bool
	/// Gets the preview layer once, so the session can keep it upright as the window turns.
	let onPreviewLayer: (AVCaptureVideoPreviewLayer) -> Void

	func makeUIView(context: Context) -> CameraPreviewView {
		let view = CameraPreviewView()
		view.videoPreviewLayer.session = session
		view.videoPreviewLayer.videoGravity = .resizeAspectFill
		onPreviewLayer(view.videoPreviewLayer)
		return view
	}

	func updateUIView(_ view: CameraPreviewView, context: Context) {
		let connection = view.videoPreviewLayer.connection
		if connection?.isVideoMirroringSupported == true {
			connection?.automaticallyAdjustsVideoMirroring = false
			connection?.isVideoMirrored = isMirrored
		}
	}
}

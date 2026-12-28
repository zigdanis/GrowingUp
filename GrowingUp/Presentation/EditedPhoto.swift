import Core
import SwiftUI

/// The photo the edit mode shows and where it sits on the window: the framing its saved picture shows, the one a pinch or
/// drag gives it, and which of the draft's photos it is.
///
/// The photo loads after it is selected, so the one shown before stays up meanwhile. It is not the draft's selected photo
/// then, so nothing moves it and it never counts as reframed.
struct EditedPhoto {
	/// The whole photo; `nil` until one loads.
	private(set) var photo: UIImage?
	/// Where the photo shows what its saved picture shows: saving renders nothing new from here.
	private(set) var savedFraming = PhotoFraming.identity
	private var id: UUID?
	/// The photo the pinches and drags move, and where it rests between them.
	private var gesture = PhotoFramingGesture()
	/// The whole window, safe areas included: the canvas the photo fills, as on the viewer's page.
	private var canvas = CGSize.zero
	private var safeAreaInsets = EdgeInsets()
	/// The device, whose iPad windows keep dimmed bars beside the crop frame; see `CropGeometry.padSideBar`.
	private let idiom: UIUserInterfaceIdiom

	init(idiom: UIUserInterfaceIdiom) {
		self.idiom = idiom
	}

	/// Where the photo sits now, rubber-banding while a pinch or drag moves it.
	var framing: PhotoFraming { gesture.framing }

	/// Whether a pinch or drag is moving the photo.
	var isMoving: Bool { gesture.isMoving }

	/// Whether the photo shown is the draft's selected one, so it can be framed.
	func isCurrent(for selectedID: UUID?) -> Bool { photo != nil && id == selectedID }

	/// Whether the selected photo was moved or zoomed away from where its saved picture shows it.
	func isReframed(for selectedID: UUID?) -> Bool { isCurrent(for: selectedID) && framing != savedFraming }

	/// The crop math for `photo` on this window, shared with `CropStep`: only the crop frame must stay covered, so a saved
	/// framing that fits the portrait column in a wide window reopens without being forced to zoom in to cover the whole
	/// window. `nil` until the window's size is known.
	func geometry(of photo: UIImage) -> CropGeometry? {
		guard canvas.width > 0, canvas.height > 0 else { return nil }
		return CropGeometry(image: photo, shape: .rectangle, container: canvas, insets: safeAreaInsets, idiom: idiom)
	}
}

// MARK: - Showing

extension EditedPhoto {
	/// Shows the loaded `photo`, or none, at rest on the region its saved picture shows; see `framing(showing:in:)`.
	mutating func show(_ photo: UIImage?, id: UUID?, savedCrop: PhotoCrop?) {
		self.photo = photo
		self.id = photo == nil ? nil : id
		savedFraming = photo.flatMap(geometry(of:)).map { Self.framing(showing: savedCrop, in: $0) } ?? .identity
		gesture.rest(at: savedFraming)
	}

	/// Takes the window's size and safe area. The selected photo at rest where its saved picture shows it stays there on
	/// the new canvas; one moved since keeps covering the crop frame.
	mutating func layOut(on canvas: CGSize, safeAreaInsets: EdgeInsets, selectedID: UUID?, savedCrop: PhotoCrop?) {
		let wasReframed = gesture.resting != savedFraming
		self.canvas = canvas
		self.safeAreaInsets = safeAreaInsets
		guard let geometry = geometry(for: selectedID) else { return }
		savedFraming = Self.framing(showing: savedCrop, in: geometry)
		guard wasReframed else {
			gesture.rest(at: savedFraming)
			return
		}
		gesture.settle(in: geometry)
	}

	/// Takes `framing` as the one the saved picture now shows; a photo moved since it was rendered stays where it is.
	mutating func noteSaved(_ framing: PhotoFraming) {
		savedFraming = framing
		if !gesture.isMoving, gesture.framing == framing { gesture.rest(at: framing) }
	}

	/// Where a photo shows its saved picture's region. Without a stored source-relative crop, a legacy picture keeps the
	/// viewer's aspect-fill placement.
	private static func framing(showing savedCrop: PhotoCrop?, in geometry: CropGeometry) -> PhotoFraming {
		savedCrop.map(geometry.framing(showing:)) ?? geometry.centredFraming
	}
}

// MARK: - Moving

/// Pinches and drags, which move only the selected photo. One that ends after another photo was selected just stops.
extension EditedPhoto {
	mutating func drag(by translation: CGSize, selectedID: UUID?) {
		guard let geometry = geometry(for: selectedID) else { return }
		gesture.drag(by: translation, in: geometry)
	}

	mutating func endDrag(selectedID: UUID?) {
		guard let geometry = geometry(for: selectedID) else { return gesture.stop() }
		gesture.endDrag(in: geometry)
	}

	mutating func magnify(by magnification: CGFloat, selectedID: UUID?) {
		guard let geometry = geometry(for: selectedID) else { return }
		gesture.magnify(by: magnification, in: geometry)
	}

	mutating func endMagnify(selectedID: UUID?) {
		guard let geometry = geometry(for: selectedID) else { return gesture.stop() }
		gesture.endMagnify(in: geometry)
	}

	/// Puts the selected photo back where its saved picture shows it.
	mutating func reset(selectedID: UUID?) {
		guard isCurrent(for: selectedID) else { return }
		gesture.rest(at: savedFraming)
	}

	private func geometry(for selectedID: UUID?) -> CropGeometry? {
		isCurrent(for: selectedID) ? photo.flatMap(geometry(of:)) : nil
	}
}

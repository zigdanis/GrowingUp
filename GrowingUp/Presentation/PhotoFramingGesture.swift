import CoreGraphics

/// A photo that drags and pinches move over a crop frame: where it shows now, rubber-banding past the frame's edges while
/// a gesture moves it, and where it rests between gestures, which each gesture starts from. A gesture's end settles the
/// photo back within the limits `CropGeometry` sets. The edit mode's photo and `CropStep` frame through it.
struct PhotoFramingGesture: Equatable {
	/// Where the photo shows now.
	private(set) var framing = PhotoFraming.identity
	/// Where the photo rests between gestures; a gesture moves it from here.
	private(set) var resting = PhotoFraming.identity
	/// Whether a pinch or drag is moving the photo.
	private(set) var isMoving = false

	/// Moves the photo by a drag's translation from where it rests. Returns how far, in points, the drag pulls it past
	/// where it may rest.
	@discardableResult
	mutating func drag(by translation: CGSize, in geometry: CropGeometry) -> CGFloat {
		isMoving = true
		let proposed = CGSize(
			width: resting.offset.width + translation.width, height: resting.offset.height + translation.height)
		framing.offset = geometry.rubberBandOffset(proposed, scale: framing.scale)
		let clamped = geometry.clampOffset(proposed, scale: framing.scale)
		return max(abs(proposed.width - clamped.width), abs(proposed.height - clamped.height))
	}

	/// Settles the dragged photo within the frame and rests it there.
	mutating func endDrag(in geometry: CropGeometry) {
		framing.offset = geometry.clampOffset(framing.offset, scale: framing.scale)
		resting.offset = framing.offset
		isMoving = false
	}

	/// Zooms the photo by a pinch's magnification of where it rests. Returns how far, in points, the zoom moves the
	/// photo's edges past where they may rest.
	@discardableResult
	mutating func magnify(by magnification: CGFloat, in geometry: CropGeometry) -> CGFloat {
		isMoving = true
		let proposed = resting.scale * magnification
		framing.scale = geometry.rubberBandedScale(proposed)
		framing.offset = geometry.rubberBandOffset(framing.offset, scale: framing.scale)
		// A scale past its limit moves the photo's edges by half the size it gains or loses.
		let display = geometry.displaySize
		return abs(proposed - geometry.clampScale(proposed)) * max(display.width, display.height) / 2
	}

	/// Settles the pinched photo within the zoom and the frame and rests it there.
	mutating func endMagnify(in geometry: CropGeometry) {
		rest(at: geometry.clamp(framing))
	}

	/// Shows the photo at `framing` and rests it there, ending any gesture.
	mutating func rest(at framing: PhotoFraming) {
		self.framing = framing
		resting = framing
		isMoving = false
	}

	/// Settles where the photo rests within a new canvas's limits and shows it there; a gesture under way goes on.
	mutating func settle(in geometry: CropGeometry) {
		resting = geometry.clamp(resting)
		framing = resting
	}

	/// Ends a gesture that can no longer move the photo, leaving it where it shows.
	mutating func stop() {
		isMoving = false
	}
}

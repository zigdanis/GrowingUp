//
//  CropShape.swift
//  GrowingUp
//
//  The crop geometry for a person-image slot. Describes the two fixed slots
//  (main picture, widget picture) for the in-app cropper.
//

import Core
import CoreGraphics

enum CropShape {
	/// Main app picture — portrait rectangle.
	case rectangle
	/// Widget picture — circular avatar.
	case circle

	/// Whether the crop window is drawn as a circle. The stored image is still a full opaque square, as JPEG would turn
	/// transparent corners black.
	var isCircular: Bool { self == .circle }

	/// Longest-side target, in pixels, for the persisted image. Downscale only —
	/// the main picture is shown full-screen (~1800px is ample at 3x), the widget
	/// picture shares the budget of pictures derived from the main photo.
	var maxPixelSize: CGFloat {
		switch self {
		case .rectangle: return 1800
		case .circle: return WidgetPictureDeriver.maxPixelSide
		}
	}
}

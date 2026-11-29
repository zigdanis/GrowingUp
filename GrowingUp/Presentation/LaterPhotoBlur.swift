import SwiftUI

/// Softens a photo taken after the day the ruler shows, without darkening or greying it.
struct LaterPhotoBlur: ViewModifier {
	let isActive: Bool
	let animation: Animation?

	func body(content: Content) -> some View {
		content
			.blur(radius: isActive ? 2 : 0, opaque: true)
			.contrast(isActive ? 0.85 : 1)
			.animation(animation, value: isActive)
	}
}

import SwiftUI

struct LaterPhotoFade: ViewModifier {
	let isActive: Bool
	let animation: Animation?

	func body(content: Content) -> some View {
		content
			.saturation(isActive ? 0.15 : 1)
			.contrast(isActive ? 0.75 : 1)
			.brightness(isActive ? -0.12 : 0)
			.animation(animation, value: isActive)
	}
}

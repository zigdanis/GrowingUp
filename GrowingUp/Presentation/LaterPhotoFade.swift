import SwiftUI

/// Washes out a photo taken after the day the time ruler shows, so a face the person has not grown into yet reads as a
/// look ahead rather than how they looked then.
struct LaterPhotoFade: ViewModifier {
	let isActive: Bool
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	func body(content: Content) -> some View {
		content
			.saturation(isActive ? 0.15 : 1)
			.contrast(isActive ? 0.75 : 1)
			.brightness(isActive ? -0.12 : 0)
			.animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isActive)
	}
}

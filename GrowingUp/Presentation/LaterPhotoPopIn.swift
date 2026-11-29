import SwiftUI

/// How a mark arrives: it grows from a little small while it fades in.
struct LaterPhotoPopIn: ViewModifier {
	let amount: Double

	func body(content: Content) -> some View {
		content
			.scaleEffect(0.6 + 0.4 * amount)
			.opacity(min(amount * 2, 1))
	}
}

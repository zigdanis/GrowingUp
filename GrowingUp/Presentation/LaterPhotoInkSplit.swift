import SwiftUI

/// The riso inks as a flat spot-colour print, without dots: coral, blue, yellow and a navy key on cream paper, at the
/// photo's own brightness.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before
/// the scrim and the text. The look's constants are at the top of its section in `LaterPhoto.metal`.
struct LaterPhotoInkSplit: ViewModifier, Animatable {
	/// 0 leaves the photo untouched, 1 is the full look; in between is a cross-fade.
	var amount: Double

	@Environment(\.displayScale)
	private var displayScale

	nonisolated var animatableData: Double {
		get { amount }
		set { amount = newValue }
	}

	func body(content: Content) -> some View {
		content.colorEffect(ShaderLibrary.default.laterPhotoInkSplit(.boundingRect, .float(amount), .float(displayScale)), isEnabled: amount > 0)
	}
}

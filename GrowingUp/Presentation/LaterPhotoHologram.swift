import SwiftUI

/// The hologram on a photo shown before the day it was taken: grey with a diagonal rainbow over it. The shader is in
/// `LaterPhoto.metal`.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before the
/// scrim and the text. Animate `amount` to fade it in and out.
struct LaterPhotoHologram: ViewModifier, Animatable {
	/// 0 leaves the photo untouched, 1 is the hologram; in between is a cross-fade.
	var amount: Double

	nonisolated var animatableData: Double {
		get { amount }
		set { amount = newValue }
	}

	func body(content: Content) -> some View {
		content.colorEffect(ShaderLibrary.default.laterPhotoHologram(.boundingRect, .float(amount)), isEnabled: amount > 0)
	}
}

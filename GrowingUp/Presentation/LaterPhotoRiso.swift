import SwiftUI

/// A risograph print of the photo: coral, blue and yellow halftone on cream paper, a deep navy key line for eyes and
/// mouth, teeth and catchlights left as bare paper.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before
/// the scrim and the text. The look's constants are at the top of its section in `LaterPhoto.metal`.
struct LaterPhotoRiso: ViewModifier, Animatable {
	/// The furthest the shader reads from a pixel, in points: its ring is 2.6 pt on a mosaic tile and grows with the
	/// layer's width up to 15.6 pt.
	private static let reach = CGSize(width: 16, height: 16)

	/// 0 leaves the photo untouched, 1 is the full look; in between is a cross-fade.
	var amount: Double

	@Environment(\.displayScale)
	private var displayScale

	nonisolated var animatableData: Double {
		get { amount }
		set { amount = newValue }
	}

	func body(content: Content) -> some View {
		content.layerEffect(
			ShaderLibrary.default.laterPhotoRiso(.boundingRect, .float(amount), .float(displayScale)), maxSampleOffset: Self.reach, isEnabled: amount > 0)
	}
}

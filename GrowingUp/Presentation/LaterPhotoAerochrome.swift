import SwiftUI

/// False-colour film: warm hues, skin and fur among them, move one step towards rose, green turns pink, blue indigo,
/// colourless things take a tint that follows their tone, and shadows lift into lavender. An iris keeps its colour.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before
/// the scrim and the text. The look's constants are at the top of its section in `LaterPhoto.metal`.
struct LaterPhotoAerochrome: ViewModifier, Animatable {
	/// The furthest the shader reads from a pixel, in points: its outer ring is 9.5 pt on a mosaic tile and stops growing
	/// at 23.75 pt.
	private static let reach = CGSize(width: 24, height: 24)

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
			ShaderLibrary.default.laterPhotoAerochrome(.boundingRect, .float(amount), .float(displayScale)), maxSampleOffset: Self.reach, isEnabled: amount > 0)
	}
}

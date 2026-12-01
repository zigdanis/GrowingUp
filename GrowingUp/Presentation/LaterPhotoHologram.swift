import SwiftUI

/// The hologram on a photo shown before the day it was taken: grey with a diagonal rainbow over it, breathing slowly
/// back to the photo and in again while it is on. The shader is in `LaterPhoto.metal`.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before the
/// scrim and the text. Animate `amount` to fade it in and out.
struct LaterPhotoHologram: ViewModifier, Animatable {
	/// One breath, from the full hologram to the photo and back, in seconds.
	private static let breath: TimeInterval = 3

	/// 0 leaves the photo untouched, 1 is the hologram; in between is a cross-fade.
	var amount: Double

	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	nonisolated var animatableData: Double {
		get { amount }
		set { amount = newValue }
	}

	func body(content: Content) -> some View {
		// Every photo breathes on the same clock, so a mosaic of them rises and falls together.
		TimelineView(.animation(paused: amount == 0 || reduceMotion)) { timeline in
			let level = amount * (reduceMotion ? 1 : Self.depth(at: timeline.date))
			content.colorEffect(ShaderLibrary.default.laterPhotoHologram(.boundingRect, .float(level)), isEnabled: level > 0)
		}
	}

	/// How much of the hologram shows at `date`: 1 at the top of a breath, 0 at the bottom, eased between.
	static func depth(at date: Date) -> Double {
		let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: breath) / breath
		return 0.5 + 0.5 * cos(2 * .pi * phase)
	}
}

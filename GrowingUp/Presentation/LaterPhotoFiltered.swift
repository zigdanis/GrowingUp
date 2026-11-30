import SwiftUI

/// The chosen `LaterPhotoFilter` on a photo layer, at `amount` (0 is the untouched photo). Animate `amount` to fade it
/// in and out.
///
/// Apply it to the photo layer only, once the photo is framed and clipped to the place it is shown in, and before
/// the scrim and the text.
struct LaterPhotoFiltered: ViewModifier {
	let filter: LaterPhotoFilter
	var amount: Double

	func body(content: Content) -> some View {
		switch filter {
		case .riso: content.modifier(LaterPhotoRiso(amount: amount))
		case .inkSplit: content.modifier(LaterPhotoInkSplit(amount: amount))
		case .aerochrome: content.modifier(LaterPhotoAerochrome(amount: amount))
		}
	}
}

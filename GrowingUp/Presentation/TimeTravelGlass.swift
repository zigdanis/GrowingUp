import SwiftUI

/// The glass behind the time ruler's controls, in `shape`: Liquid Glass where available, else a frosted material with a
/// hairline edge. Unlike the edit mode's dark glass, it follows the theme: light over the light mosaic, dark over a photo.
struct TimeTravelGlass<GlassShape: Shape>: View {
	let shape: GlassShape

	var body: some View {
		#if compiler(>=6.2)
			if #available(iOS 26.0, *) {
				Color.clear.glassEffect(.regular, in: shape)
			} else {
				legacy
			}
		#else
			legacy
		#endif
	}

	private var legacy: some View {
		shape.fill(.regularMaterial)
			.overlay { shape.stroke(.primary.opacity(0.12), lineWidth: 1) }
			.shadow(color: .black.opacity(0.18), radius: 10, y: 4)
	}
}

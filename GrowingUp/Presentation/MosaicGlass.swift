import SwiftUI

/// The glass of the mosaic's cards and floating controls, in `shape`: Liquid Glass where available, else a material
/// with a hairline edge. Unlike the edit mode's glass, which lies on photos, it follows the mosaic's light or dark look.
struct MosaicGlass<GlassShape: Shape>: View {
	let shape: GlassShape
	/// Lifts a floating control off the tiles where there is no Liquid Glass.
	var castsShadow = false

	var body: some View {
		if #available(iOS 26.0, *) {
			Color.clear.glassEffect(.regular, in: shape)
		} else {
			legacy
		}
	}

	private var legacy: some View {
		shape.fill(.regularMaterial)
			.overlay { shape.stroke(.primary.opacity(0.12), lineWidth: 1) }
			.shadow(color: .black.opacity(castsShadow ? 0.18 : 0), radius: 10, y: 4)
	}
}

import SwiftUI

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

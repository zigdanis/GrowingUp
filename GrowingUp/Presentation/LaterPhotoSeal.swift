import SwiftUI

/// An amber seal with a seedling and the age the photo was taken at, such as "18 years": a sticker on the photo that
/// says where in the person's life the picture comes from. It is as wide as its label needs.
struct LaterPhotoSeal: View {
	let label: String
	/// The page's seal is a size up from the tile's.
	let isLarge: Bool
	@ScaledMetric(relativeTo: .footnote)
	private var tileTextSize: CGFloat = LaterPhotoSealMetrics.tileTextSize
	@ScaledMetric(relativeTo: .callout)
	private var pageTextSize: CGFloat = LaterPhotoSealMetrics.pageTextSize

	var body: some View {
		let textSize = isLarge ? pageTextSize : tileTextSize
		HStack(spacing: textSize * 0.3) {
			LaterPhotoSprout()
				.fill(LaterPhotoSealMetrics.sprout)
				.frame(width: textSize * 0.95, height: textSize * 0.9)
			Text(label)
				.font(.system(size: textSize, weight: .bold, design: .rounded))
				.foregroundStyle(LaterPhotoSealMetrics.ink)
				.lineLimit(1)
				.minimumScaleFactor(0.7)
		}
		.padding(.horizontal, textSize * 0.75)
		.padding(.vertical, textSize * 0.42)
		.background { Capsule().fill(LaterPhotoSealMetrics.face) }
		.padding(LaterPhotoSealMetrics.rimWidth)
		.background {
			LaterPhotoSealShape()
				.fill(LaterPhotoSealMetrics.rim.shadow(.drop(color: .black.opacity(0.35), radius: textSize * 0.28, y: textSize * 0.15)))
		}
		.rotationEffect(.degrees(LaterPhotoSealMetrics.tilt))
	}
}

import SwiftUI

/// The `sticker` style's mark on the full-screen page, where no corner is free to lift: a small paper label on its
/// butter sheet, printed like the underside of a tile's lifted corner.
struct LaterPhotoPaperLabel: View {
	let label: String
	@ScaledMetric(relativeTo: .callout)
	private var textSize: CGFloat = LaterPhotoStickerMetrics.pageTextSize
	@Environment(\.colorScheme)
	private var colorScheme

	var body: some View {
		HStack(spacing: textSize * 0.3) {
			LaterPhotoSprout()
				.fill(LaterPhotoStickerMetrics.sprout)
				.frame(width: textSize * 0.95, height: textSize * 0.9)
			Text(label)
				.font(.system(size: textSize, weight: .bold, design: .rounded))
				.foregroundStyle(LaterPhotoPaper.ink)
				.lineLimit(1)
				.minimumScaleFactor(0.7)
		}
		.padding(.horizontal, textSize * 0.62)
		.padding(.vertical, textSize * 0.4)
		.background { RoundedRectangle(cornerRadius: textSize * 0.5, style: .continuous).fill(LaterPhotoPaper.underside) }
		.padding(LaterPhotoStickerMetrics.pageSheetWidth)
		.background {
			RoundedRectangle(cornerRadius: textSize * 0.5 + LaterPhotoStickerMetrics.pageSheetWidth, style: .continuous)
				.fill(
					LaterPhotoPaper.butter(for: colorScheme).shadow(.drop(color: .black.opacity(0.35), radius: textSize * 0.28, y: textSize * 0.15)))
		}
		.rotationEffect(.degrees(LaterPhotoStickerMetrics.tilt))
	}
}

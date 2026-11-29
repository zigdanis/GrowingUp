import SwiftUI

/// A style's mark on the full-screen page: the seal, or the sticker's paper label.
struct LaterPhotoPageMark: View {
	let style: LaterPhotoStyle
	let label: String

	var body: some View {
		switch style {
		case .seal, .sealedSheet:
			LaterPhotoSeal(label: label, isLarge: true)
				.dynamicTypeSize(...LaterPhotoSealMetrics.largestTextSize)
		case .sticker:
			LaterPhotoPaperLabel(label: label)
				.dynamicTypeSize(...LaterPhotoStickerMetrics.largestPageTextSize)
		}
	}
}

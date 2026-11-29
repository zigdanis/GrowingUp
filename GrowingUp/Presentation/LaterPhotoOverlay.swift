import SwiftUI

/// The mark of a photo taken after the shown day on a mosaic tile, drawn over the photo and its gradient and under the
/// text. `amount` runs 0…1 with the picture animation; `label` is the age the photo was taken at, written plainly, such
/// as "18 years" or "Under 1".
struct LaterPhotoOverlay: View, Animatable {
	let style: LaterPhotoStyle
	var amount: Double
	let label: String
	let cornerRadius: CGFloat

	nonisolated var animatableData: Double {
		get { amount }
		set { amount = newValue }
	}

	var body: some View {
		ZStack {
			if amount > 0 {
				mark
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.allowsHitTesting(false)
		.accessibilityHidden(true)
	}

	@ViewBuilder private var mark: some View {
		switch style {
		case .seal:
			tileSeal(gap: LaterPhotoSealMetrics.tileGap)
		case .sealedSheet:
			LaterPhotoSheet(width: LaterPhotoSealedSheetMetrics.sheetWidth * amount, cornerRadius: cornerRadius)
			tileSeal(gap: LaterPhotoSealedSheetMetrics.sealGap)
		case .sticker:
			let sheetWidth = LaterPhotoStickerMetrics.sheetWidth
			LaterPhotoSheet(width: sheetWidth * amount, cornerRadius: cornerRadius)
			GeometryReader { geometry in
				LaterPhotoPeel(label: label, cornerRadius: max(cornerRadius - sheetWidth, 0))
					.dynamicTypeSize(...LaterPhotoStickerMetrics.largestPeelTextSize)
					.frame(maxWidth: geometry.size.width * LaterPhotoStickerMetrics.largestPeel, alignment: .trailing)
					.scaleEffect(amount, anchor: .bottomTrailing)
					.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
					.padding(sheetWidth * amount)
			}
		}
	}

	private func tileSeal(gap: CGFloat) -> some View {
		GeometryReader { geometry in
			LaterPhotoSeal(label: label, isLarge: false)
				.dynamicTypeSize(...LaterPhotoSealMetrics.largestTextSize)
				.frame(maxWidth: geometry.size.width * LaterPhotoSealMetrics.widestOnTile, alignment: .trailing)
				.modifier(LaterPhotoPopIn(amount: amount))
				.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
				.padding(gap)
		}
	}
}

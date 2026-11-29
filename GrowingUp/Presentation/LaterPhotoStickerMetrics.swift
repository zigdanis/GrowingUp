import SwiftUI

/// The look of the `sticker` style.
enum LaterPhotoStickerMetrics {
	static let sheetWidth: CGFloat = 6
	static let sprout = LaterPhotoSealMetrics.sprout

	/// The label printed on the lifted corner; it follows Dynamic Type up to `largestPeelTextSize`, and the corner grows
	/// with it up to `largestPeel` of the tile's width.
	static let peelTextSize: CGFloat = 11
	static let largestPeelTextSize = DynamicTypeSize.xLarge
	static let largestPeel: CGFloat = 0.5
	/// How far the label keeps from the underside's leading and top edges.
	static let peelInset = CGSize(width: 8, height: 6)

	/// The paper label that stands in for the corner on the full-screen page.
	static let pageTextSize: CGFloat = 16
	static let largestPageTextSize = DynamicTypeSize.xxxLarge
	static let pageSheetWidth: CGFloat = 2.5
	static let tilt: Double = -4
}

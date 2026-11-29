import SwiftUI

/// The look of the `seal` style, which `sealedSheet` shares for its seal.
enum LaterPhotoSealMetrics {
	/// The app's time-travel amber and its ink, so the seal belongs with the date capsule and the amber date line.
	static let face = TimeTravelAccent.amber
	static let ink = TimeTravelAccent.onAmber
	static let rim = Color.white
	static let sprout = Color(red: 0.10, green: 0.42, blue: 0.20)

	/// The label's size at the default text size; it follows Dynamic Type up to `largestTextSize`.
	static let tileTextSize: CGFloat = 13
	static let pageTextSize: CGFloat = 16
	static let largestTextSize = DynamicTypeSize.xxxLarge
	/// The white scalloped edge round the amber face.
	static let rimWidth: CGFloat = 2.2
	static let tilt: Double = -4

	/// From the tile's bottom and trailing edges.
	static let tileGap: CGFloat = 8
	/// The share of the tile's width the seal may take at the largest text sizes, where its label shrinks to fit.
	static let widestOnTile: CGFloat = 0.6
}

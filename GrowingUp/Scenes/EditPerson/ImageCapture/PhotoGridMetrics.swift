import CoreGraphics

/// Shared geometry for the photo grid so background pre-warming and live cells request the exact same pixel size.
enum PhotoGridMetrics {
	static let spacing: CGFloat = 2
	/// Wider windows, such as an unfolded iPhone Duo or iPad, add columns rather than ever-larger thumbnails.
	static let minimumThumbnailSide: CGFloat = 120

	static func columnCount(for width: CGFloat) -> Int {
		max(3, Int((width + spacing) / (minimumThumbnailSide + spacing)))
	}

	static func cellSide(for width: CGFloat) -> CGFloat {
		guard width > 0 else { return minimumThumbnailSide }
		let columns = columnCount(for: width)
		return (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
	}

	static func thumbnailPixels(forWidth width: CGFloat, scale: CGFloat) -> CGFloat {
		(cellSide(for: width) * max(scale, 1)).rounded()
	}
}

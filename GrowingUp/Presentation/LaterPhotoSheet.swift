import SwiftUI

/// The butter sheet a tile's photo sits on as a sticker: a margin round the tile with the small shadow the sticker's
/// edge throws on it. The tile's own clip rounds its outside.
struct LaterPhotoSheet: View {
	/// How wide the margin is.
	let width: CGFloat
	/// The tile's corner radius; the sticker's corners follow it.
	let cornerRadius: CGFloat
	@Environment(\.colorScheme)
	private var colorScheme

	var body: some View {
		GeometryReader { geometry in
			margin(in: geometry.size)
				.fill(
					LaterPhotoPaper.butter(for: colorScheme).shadow(.inner(color: .black.opacity(0.24), radius: 1.2, y: 0.5)),
					style: FillStyle(eoFill: true))
		}
	}

	/// The sheet outside the sticker. It runs past the tile, so its inner shadow has no outer edge in view.
	private func margin(in size: CGSize) -> Path {
		let tile = CGRect(origin: .zero, size: size)
		var margin = Path(tile.insetBy(dx: -40, dy: -40))
		margin.addPath(
			Path(roundedRect: tile.insetBy(dx: width, dy: width), cornerRadius: max(cornerRadius - width, 0), style: .continuous))
		return margin
	}
}

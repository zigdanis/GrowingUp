import SwiftUI

/// The bottom-trailing corner of a sticker lifted off its sheet and folded back over the picture. The sheet shows in
/// the corner, and the sticker's white underside carries the age the photo was taken at and a seedling, so the lifted
/// corner says what the sticker is. It is always light and curled, a corner and never a band.
struct LaterPhotoPeel: View {
	let label: String
	/// The radius of the sticker's corner that lifts.
	let cornerRadius: CGFloat
	@ScaledMetric(relativeTo: .caption2)
	private var textSize: CGFloat = LaterPhotoStickerMetrics.peelTextSize
	@Environment(\.colorScheme)
	private var colorScheme

	var body: some View {
		LaterPhotoPeelLayout(inset: LaterPhotoStickerMetrics.peelInset) {
			Text(label)
				.font(.system(size: textSize, weight: .bold, design: .rounded))
				.foregroundStyle(LaterPhotoPaper.ink)
				.lineLimit(1)
				.minimumScaleFactor(0.75)
			LaterPhotoSprout()
				.fill(LaterPhotoStickerMetrics.sprout)
				.frame(width: textSize, height: textSize * 0.95)
		}
		.background {
			GeometryReader { geometry in
				paper(side: geometry.size.width)
			}
		}
	}

	/// The sheet in the corner and the underside folded over the picture, in a square `side` wide whose bottom-trailing
	/// corner is the sticker's.
	private func paper(side: CGFloat) -> some View {
		let radius = min(cornerRadius, side / 2)
		let lifted = Path { path in
			path.move(to: CGPoint(x: 0, y: side))
			path.addLine(to: CGPoint(x: side, y: 0))
			path.addLine(to: CGPoint(x: side, y: side - radius))
			path.addArc(tangent1End: CGPoint(x: side, y: side), tangent2End: CGPoint(x: side - radius, y: side), radius: radius)
			path.closeSubpath()
		}
		let underside = Path { path in
			path.move(to: CGPoint(x: 0, y: side))
			path.addLine(to: CGPoint(x: 0, y: radius))
			path.addArc(tangent1End: .zero, tangent2End: CGPoint(x: radius, y: 0), radius: radius)
			path.addLine(to: CGPoint(x: side, y: 0))
			path.closeSubpath()
		}
		return ZStack {
			lifted.fill(LaterPhotoPaper.butter(for: colorScheme).shadow(.inner(color: .black.opacity(0.32), radius: side * 0.09)))
			underside
				.fill(
					LinearGradient(
						stops: [
							.init(color: Color(red: 0.80, green: 0.76, blue: 0.68), location: 0),
							.init(color: LaterPhotoPaper.underside, location: 0.16),
							.init(color: LaterPhotoPaper.underside, location: 0.7),
							.init(color: Color(red: 0.96, green: 0.94, blue: 0.90), location: 1)
						],
						startPoint: UnitPoint(x: 0.5, y: 0.5), endPoint: UnitPoint(x: 0.1, y: 0.1))
				)
				.shadow(color: .black.opacity(0.2), radius: 1.5, x: -0.5, y: -0.5)
				.shadow(color: .black.opacity(0.3), radius: side * 0.1, x: -side * 0.05, y: -side * 0.05)
		}
	}
}

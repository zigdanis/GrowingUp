import SwiftUI

/// A seedling with two leaves: the photo shows what the person grows into.
struct LaterPhotoSprout: Shape {
	func path(in rect: CGRect) -> Path {
		func point(_ across: CGFloat, _ down: CGFloat) -> CGPoint {
			CGPoint(x: rect.minX + across * rect.width, y: rect.minY + down * rect.height)
		}
		var sprout = Path()
		sprout.move(to: point(0.5, 0.66))
		sprout.addQuadCurve(to: point(0.0, 0.30), control: point(0.44, 0.20))
		sprout.addQuadCurve(to: point(0.5, 0.66), control: point(0.06, 0.72))
		sprout.closeSubpath()
		sprout.move(to: point(0.5, 0.52))
		sprout.addQuadCurve(to: point(1.0, 0.0), control: point(0.50, 0.0))
		sprout.addQuadCurve(to: point(0.5, 0.52), control: point(1.0, 0.56))
		sprout.closeSubpath()
		var stem = Path()
		stem.move(to: point(0.5, 1.0))
		stem.addLine(to: point(0.5, 0.5))
		sprout.addPath(stem.strokedPath(StrokeStyle(lineWidth: rect.width * 0.14, lineCap: .round)))
		return sprout
	}
}

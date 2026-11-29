import SwiftUI

/// The seal's outline: a capsule with a scalloped edge, a round seal when it is as wide as it is tall and a short tag
/// when its label needs the room.
struct LaterPhotoSealShape: Shape {
	func path(in rect: CGRect) -> Path {
		let radius = min(rect.width, rect.height) / 2
		let straight = max(rect.width - 2 * radius, 0)
		let arc = CGFloat.pi * radius
		let perimeter = 2 * (straight + arc)
		guard perimeter > 0 else { return Path() }
		let scallops = max(8, (perimeter / (radius * 0.62)).rounded())
		let depth = radius * 0.09
		let steps = Int(scallops) * 8
		var path = Path()
		for step in 0..<steps {
			let travelled = perimeter * CGFloat(step) / CGFloat(steps)
			let dip = depth * (0.5 - 0.5 * cos(2 * .pi * scallops * travelled / perimeter))
			let point = Self.point(at: travelled, dip: dip, in: rect, radius: radius, straight: straight)
			if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
		}
		path.closeSubpath()
		return path
	}

	/// The point `travelled` along the capsule's edge, clockwise from the start of its top side, set `dip` inside it.
	private static func point(at travelled: CGFloat, dip: CGFloat, in rect: CGRect, radius: CGFloat, straight: CGFloat) -> CGPoint {
		let arc = CGFloat.pi * radius
		if travelled < straight {
			return CGPoint(x: rect.minX + radius + travelled, y: rect.midY - radius + dip)
		}
		if travelled < straight + arc {
			let angle = -CGFloat.pi / 2 + (travelled - straight) / radius
			return CGPoint(x: rect.maxX - radius + (radius - dip) * cos(angle), y: rect.midY + (radius - dip) * sin(angle))
		}
		if travelled < 2 * straight + arc {
			return CGPoint(x: rect.maxX - radius - (travelled - straight - arc), y: rect.midY + radius - dip)
		}
		let angle = CGFloat.pi / 2 + (travelled - 2 * straight - arc) / radius
		return CGPoint(x: rect.minX + radius + (radius - dip) * cos(angle), y: rect.midY + (radius - dip) * sin(angle))
	}
}

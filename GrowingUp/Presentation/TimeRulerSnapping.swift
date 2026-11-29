import SwiftUI

struct TimeRulerSnapping: ScrollTargetBehavior {
	let settle: (CGFloat) -> CGFloat

	func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
		target.rect.origin.x = settle(target.rect.origin.x)
	}
}

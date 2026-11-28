import SwiftUI

/// Brings a flung time-ruler scale to rest on a day rather than between two, so the scale ends where it points.
struct TimeRulerSnapping: ScrollTargetBehavior {
	/// Where the scale settles from a fling that would stop at the given offset.
	let settle: (CGFloat) -> CGFloat

	func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
		target.rect.origin.x = settle(target.rect.origin.x)
	}
}

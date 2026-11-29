import SwiftUI

/// Sizes the square a lifted corner folds within, so that its first subview, the label, fits on one line inside the
/// triangle the underside shows, and puts its second, the seedling, under the label.
///
/// The underside is the square's top-leading half: full width along the top, narrowing to nothing at the bottom.
struct LaterPhotoPeelLayout: Layout {
	/// How far the label keeps from the square's leading and top edges.
	let inset: CGSize
	private static let clearance: CGFloat = 3

	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		guard let label = subviews.first?.sizeThatFits(.unspecified) else { return .zero }
		let fitted = inset.width + label.width + inset.height + label.height + Self.clearance
		let side = min(fitted, proposal.width ?? fitted)
		return CGSize(width: side, height: side)
	}

	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		guard let label = subviews.first else { return }
		let height = label.sizeThatFits(.unspecified).height
		// The fold crosses the label's lower edge this far from the leading edge.
		let width = bounds.width - inset.width - inset.height - height - Self.clearance
		label.place(
			at: CGPoint(x: bounds.minX + inset.width, y: bounds.minY + inset.height), anchor: .topLeading,
			proposal: ProposedViewSize(width: max(width, 0), height: height))
		guard subviews.count > 1 else { return }
		subviews[1].place(
			at: CGPoint(x: bounds.minX + inset.width, y: bounds.minY + inset.height + height + 2), anchor: .topLeading,
			proposal: .unspecified)
	}
}

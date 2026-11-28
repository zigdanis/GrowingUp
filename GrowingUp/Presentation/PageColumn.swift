import SwiftUI

/// Keeps the viewer's floating controls in the column a person's page lays its age and birthday line in: the window on
/// a phone, a centred column on iPad, and the trailing half of a landscape window, clear of an iPhone Duo's fold.
struct PageColumn: ViewModifier {
	let layout: PersonPageLayout
	/// The whole window, safe areas included.
	let window: CGSize
	/// The window's trailing safe area, which the content's frame already excludes.
	let trailingInset: CGFloat

	func body(content: Content) -> some View {
		switch layout {
		case .phone:
			content
		case .widePortrait:
			content
				.frame(maxWidth: layout.columnWidth)
				.frame(maxWidth: .infinity)
		case .landscape:
			content
				.frame(maxWidth: layout.columnWidth)
				.frame(width: max(0, window.width / 2 - trailingInset))
				.frame(maxWidth: .infinity, alignment: .trailing)
		}
	}
}

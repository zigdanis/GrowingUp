import SwiftUI

/// Presents the widget guide and reports whether it is on screen until it has fully left, so the "On widget" sheet can
/// wait for it: a sheet asked for while another is still dismissing is dropped.
struct WidgetGuidePresentation: ViewModifier {
	@Binding var isPresented: Bool
	@Binding var isOnScreen: Bool
	let entry: AgeEntry?
	let now: () -> Date

	func body(content: Content) -> some View {
		content.sheet(
			isPresented: $isPresented, onDismiss: { isOnScreen = false },
			content: {
				WidgetGuideSheet(entry: entry, now: now)
					.onAppear { isOnScreen = true }
			})
	}
}

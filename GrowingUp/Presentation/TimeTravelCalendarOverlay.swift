import SwiftUI

/// The time ruler's calendar card over a whole screen, the mosaic or the viewer, while `isShown`.
struct TimeTravelCalendarOverlay: ViewModifier {
	let presenter: PeoplePresenter
	@Binding var isShown: Bool
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	func body(content: Content) -> some View {
		content
			.overlay {
				if isShown, let range = presenter.referenceRange {
					TimeTravelCalendarCard(
						currentDay: presenter.referenceClock.currentDay, range: range, onSelect: { presenter.setReferenceDay($0) },
						onDismiss: { isShown = false }
					)
					.transition(.opacity)
				}
			}
			.animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isShown)
	}
}

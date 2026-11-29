import Core
import SwiftUI

struct MosaicTimeTravelBar: View {
	private static let clockClearance = GlassCircleButton.diameter + 16

	let presenter: PeoplePresenter
	let zoom: Namespace.ID
	@Binding var isShowingCalendar: Bool
	let onAdd: () -> Void
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	var body: some View {
		TimeTravelControls(
			presenter: presenter, persons: presenter.storedPersons, birthDay: nil, activePhotoID: nil,
			showsRelaunchReminder: presenter.referenceClock.didLaunchShifted, dockBottomPadding: 0,
			isShowingCalendar: $isShowingCalendar
		) { open in
			closedControls(open: open)
				.frame(maxWidth: .infinity, minHeight: GlassCircleButton.diameter)
		} compact: { capsule in
			HStack(spacing: 10) {
				capsule
				if presenter.canAdd { roundAddButton }
			}
			.minimumScaleFactor(0.75)
			.padding(.horizontal, 16)
		}
		.animation(reduceMotion ? nil : .snappy(duration: 0.3), value: presenter.timeTravelDock)
	}

	private var showsClock: Bool { presenter.referenceRange != nil }

	@ViewBuilder
	private func closedControls(open: @escaping () -> Void) -> some View {
		switch (presenter.canAdd, showsClock) {
		case (true, true):
			ViewThatFits(in: .horizontal) {
				addCapsule
					.fixedSize()
					.padding(.horizontal, Self.clockClearance)
					.frame(maxWidth: .infinity)
					.overlay(alignment: .trailing) {
						GlassCircleButton.clock(action: open)
							.padding(.trailing, 16)
					}
				HStack(spacing: 10) {
					addCapsule
						.minimumScaleFactor(0.8)
					GlassCircleButton.clock(action: open)
				}
				.padding(.horizontal, 16)
			}
		case (true, false):
			addCapsule
		case (false, true):
			GlassCircleButton.clock(action: open)
				.padding(.trailing, 16)
				.frame(maxWidth: .infinity, alignment: .trailing)
		case (false, false):
			EmptyView()
		}
	}

	private var addCapsule: some View {
		// A new person's edit mode grows out of the button, which no selected person names.
		FloatingCapsuleButton(title: "Add person", systemImage: "plus", action: onAdd, zoomSource: (UUID?.none, zoom))
			.keyboardShortcut("n", modifiers: .command)
			.accessibilityIdentifier("person.add")
	}

	private var roundAddButton: some View {
		GlassCircleButton(systemImage: "plus", title: "Add person", action: onAdd)
			.keyboardShortcut("n", modifiers: .command)
			.accessibilityIdentifier("person.add")
			// A transition source clips only to rounded rectangles; half the side rounds it into the circle.
			.matchedTransitionSource(id: UUID?.none, in: zoom) { source in
				source
					.background(.clear)
					.clipShape(.rect(cornerRadius: GlassCircleButton.diameter / 2))
			}
	}
}

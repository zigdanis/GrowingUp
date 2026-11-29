import Core
import SwiftUI

/// The mosaic's bottom controls once the people are read: in the present, "Add person" with the clock button at the
/// trailing edge, once there is anyone to look back at; on another day, the amber capsule with a round "Add" beside it, so
/// people can still be added; and the open dock in place of both. "Add" stays the source of the zoom a new person grows
/// out of.
///
/// "Add person" stays centred while the clock button fits beside it with room to spare; in a narrow window or at large
/// text sizes the two sit side by side instead, and never overlap.
struct MosaicTimeTravelBar: View {
	/// How far the clock button reaches in from the trailing edge, which a centred "Add person" keeps clear of on both
	/// sides.
	private static let clockClearance = GlassCircleButton.diameter + 16

	let presenter: PeoplePresenter
	let zoom: Namespace.ID
	/// Whether the time ruler's calendar is open over the mosaic: the dock's date opens it, and the ruler gives way to it.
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
			// Long Russian dates beside "Today" and "+" shrink a little rather than truncate.
			.minimumScaleFactor(0.75)
			.padding(.horizontal, 16)
		}
		.animation(reduceMotion ? nil : .snappy(duration: 0.3), value: presenter.timeTravelDock)
	}

	/// Whether there is anyone to look back at, which the clock button needs.
	private var showsClock: Bool { presenter.referenceRange != nil }

	/// "Add person" centred with the clock button at the trailing edge, or both side by side where that does not fit.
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

	/// "Add" folded into a glass circle beside the capsule on another day.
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

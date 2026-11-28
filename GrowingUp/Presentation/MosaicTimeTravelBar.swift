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
	private static let clockClearance = TimeTravelClockButton.diameter + 16

	let presenter: PeoplePresenter
	let zoom: Namespace.ID
	/// Whether the time ruler's calendar is open over the mosaic: the dock's date opens it, and the ruler gives way to it.
	@Binding var isShowingCalendar: Bool
	let onAdd: () -> Void
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		let clock = presenter.referenceClock
		Group {
			switch presenter.timeTravelDock {
			case .closed:
				closedControls
					.frame(maxWidth: .infinity, minHeight: TimeTravelClockButton.diameter)
			case .compact:
				if let day = clock.day {
					HStack(spacing: 10) {
						TimeTravelCapsule(
							day: day, today: clock.today, showsRelaunchReminder: clock.didLaunchShifted, onOpen: open, onToday: returnToToday,
							onAcknowledgeRelaunch: clock.acknowledgeRelaunch)
						if presenter.canAdd { roundAddButton }
					}
					// Long Russian dates beside "Today" and "+" shrink a little rather than truncate.
					.minimumScaleFactor(0.75)
					.padding(.horizontal, 16)
					.frame(maxWidth: .infinity)
				}
			case .open:
				if let range = presenter.referenceRange {
					let scale = TimeRulerScale(range: range)
					TimeTravelDock(
						scale: scale, currentDay: clock.currentDay, today: clock.today, birthDay: nil,
						marks: TimeRulerMark.marks(for: storedPersons, in: range, today: clock.today, calendar: clock.calendar),
						isShifted: clock.isShifted, isActive: presenter.timeTravelDock == .open && !isShowingCalendar,
						onSelect: selectRulerDay, onSettle: presenter.settleScrubbedReferenceDay, onToday: returnToToday,
						onPickDate: { isShowingCalendar = true }, onCollapse: collapse
					)
					.padding(.horizontal, 12)
					.frame(maxWidth: .infinity)
					.transition(.move(edge: .bottom).combined(with: .opacity))
				}
			}
		}
		.animation(reduceMotion ? nil : .snappy(duration: 0.3), value: presenter.timeTravelDock)
	}

	/// The people the store holds: a removed person whose tile is still leaving has no marks on the ruler.
	private var storedPersons: [Person] {
		presenter.persons.filter { $0.id != presenter.leavingID }
	}

	/// Whether there is anyone to look back at, which the clock button needs.
	private var showsClock: Bool { presenter.referenceRange != nil }

	/// "Add person" centred with the clock button at the trailing edge, or both side by side where that does not fit.
	@ViewBuilder private var closedControls: some View {
		switch (presenter.canAdd, showsClock) {
		case (true, true):
			ViewThatFits(in: .horizontal) {
				addCapsule
					.fixedSize()
					.padding(.horizontal, Self.clockClearance)
					.frame(maxWidth: .infinity)
					.overlay(alignment: .trailing) {
						TimeTravelClockButton(action: open)
							.padding(.trailing, 16)
					}
				HStack(spacing: 10) {
					addCapsule
						.minimumScaleFactor(0.8)
					TimeTravelClockButton(action: open)
				}
				.padding(.horizontal, 16)
			}
		case (true, false):
			addCapsule
		case (false, true):
			TimeTravelClockButton(action: open)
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
		Button(action: onAdd) {
			Image(systemName: "plus")
				.font(.title3.weight(.semibold))
				.frame(width: TimeTravelClockButton.diameter, height: TimeTravelClockButton.diameter)
				.background { TimeTravelGlass(shape: Circle()) }
				.contentShape(Circle())
		}
		.buttonStyle(.plain)
		.foregroundStyle(.primary)
		.keyboardShortcut("n", modifiers: .command)
		.accessibilityLabel(Text("Add person"))
		.accessibilityShowsLargeContentViewer {
			Image(systemName: "plus")
			Text("Add person")
		}
		.accessibilityIdentifier("person.add")
		// A transition source clips only to rounded rectangles; half the side rounds it into the circle.
		.matchedTransitionSource(id: UUID?.none, in: zoom) { source in
			source
				.background(.clear)
				.clipShape(.rect(cornerRadius: TimeTravelClockButton.diameter / 2))
		}
	}

	/// A day the ruler moved to: a frame of a drag, which only the open dock's ruler moves, or a jump, written at once.
	private func selectRulerDay(_ day: CalendarDay, persist: Bool) {
		if persist {
			presenter.setReferenceDay(day)
		} else {
			presenter.scrubReferenceDay(day)
		}
	}

	private func open() {
		haptics.play(.selectionChanged)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.openTimeTravel() }
	}

	private func collapse() {
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.collapseTimeTravel() }
	}

	private func returnToToday() {
		haptics.play(.saved)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.returnToToday() }
	}
}

import Core
import SwiftUI

/// The mosaic's bottom controls once the people are read: in the present, "Add person" with the clock button at the
/// trailing edge, once there is anyone to look back at; on another day, the amber capsule with a round "Add" beside it, so
/// people can still be added; and the open dock in place of both. "Add" stays the source of the zoom a new person grows
/// out of.
struct MosaicTimeTravelBar: View {
	let presenter: PeoplePresenter
	let zoom: Namespace.ID
	let onAdd: () -> Void
	let onPickDate: () -> Void
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		let clock = presenter.referenceClock
		Group {
			switch presenter.timeTravelDock {
			case .closed:
				ZStack {
					if presenter.canAdd { addCapsule }
				}
				.frame(maxWidth: .infinity, minHeight: TimeTravelClockButton.diameter)
				.overlay(alignment: .trailing) {
					if !presenter.persons.isEmpty {
						TimeTravelClockButton(action: open)
							.padding(.trailing, 16)
					}
				}
			case .compact:
				if let day = clock.day {
					HStack(spacing: 10) {
						TimeTravelCapsule(
							day: day, today: clock.today, showsRelaunchReminder: clock.didLaunchShifted, onOpen: open, onToday: returnToToday,
							onAcknowledgeRelaunch: clock.acknowledgeRelaunch)
						if presenter.canAdd { roundAddButton }
					}
					.frame(maxWidth: .infinity)
				}
			case .open:
				if let range = presenter.referenceRange {
					let scale = TimeRulerScale(range: range)
					TimeTravelDock(
						scale: scale, currentDay: clock.currentDay, today: clock.today, birthDay: nil,
						marks: TimeRulerMark.marks(for: presenter.persons, in: range, today: clock.today, calendar: clock.calendar),
						isShifted: clock.isShifted, onSelect: { presenter.setReferenceDay($0) }, onToday: returnToToday, onPickDate: onPickDate,
						onCollapse: collapse
					)
					.padding(.horizontal, 12)
					.frame(maxWidth: .infinity)
					.transition(.move(edge: .bottom).combined(with: .opacity))
				}
			}
		}
		.animation(reduceMotion ? nil : .snappy(duration: 0.3), value: presenter.timeTravelDock)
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

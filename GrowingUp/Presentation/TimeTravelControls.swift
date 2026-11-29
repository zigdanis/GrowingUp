import Core
import SwiftUI

struct TimeTravelControls<Closed: View, Compact: View>: View {
	let presenter: PeoplePresenter
	let persons: [Person]
	let birthDay: CalendarDay?
	let activePhotoID: UUID?
	let showsRelaunchReminder: Bool
	let dockBottomPadding: CGFloat
	@Binding var isShowingCalendar: Bool
	@ViewBuilder let closed: (_ open: @escaping () -> Void) -> Closed
	@ViewBuilder let compact: (_ capsule: TimeTravelCapsule) -> Compact
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		let clock = presenter.referenceClock
		switch presenter.timeTravelDock {
		case .closed:
			closed(open)
		case .capsule:
			if let day = clock.day {
				compact(
					TimeTravelCapsule(
						day: day, today: clock.today, showsRelaunchReminder: showsRelaunchReminder, onOpen: open, onToday: returnToToday,
						onAcknowledgeRelaunch: clock.acknowledgeRelaunch)
				)
				.frame(maxWidth: .infinity)
			}
		case .open:
			if let range = presenter.referenceRange {
				TimeTravelDock(
					scale: TimeRulerScale(range: range), currentDay: clock.currentDay, today: clock.today, birthDay: birthDay,
					marks: TimeRulerMark.marks(for: persons, in: range, activePhotoID: activePhotoID, calendar: clock.calendar),
					isShifted: clock.isShifted, isActive: !isShowingCalendar,
					onSelect: { presenter.setReferenceDay($0, persist: $1) }, onSettle: presenter.settleReferenceDay,
					onToday: returnToToday, onPickDate: { isShowingCalendar = true }, onCollapse: collapse
				)
				.padding(.horizontal, 12)
				.padding(.bottom, dockBottomPadding)
				.frame(maxWidth: .infinity)
				.transition(.move(edge: .bottom).combined(with: .opacity))
			}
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

import Core
import SwiftUI

struct TimeTravelDock: View {
	static let maxWidth: CGFloat = 420
	private static let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)

	let scale: TimeRulerScale
	let currentDay: CalendarDay
	let today: CalendarDay
	let birthDay: CalendarDay?
	let marks: [TimeRulerMark]
	let isShifted: Bool
	let isActive: Bool
	let onSelect: (_ day: CalendarDay, _ persist: Bool) -> Void
	let onSettle: () -> Void
	let onToday: () -> Void
	let onPickDate: () -> Void
	let onCollapse: () -> Void
	@Environment(\.colorScheme)
	private var colorScheme
	@Environment(\.locale)
	private var locale
	@Environment(\.calendar)
	private var calendar

	var body: some View {
		VStack(spacing: 6) {
			VStack(spacing: 6) {
				grabber
				header
			}
			.simultaneousGesture(collapseDrag)
			TimeRuler(
				scale: scale, currentDay: currentDay, today: today, birthDay: birthDay, marks: marks, isShifted: isShifted,
				isActive: isActive, onSelect: onSelect, onSettle: onSettle, onToday: onToday, onPickDate: onPickDate)
		}
		.padding(.horizontal, 14)
		.padding(.bottom, 14)
		.frame(maxWidth: Self.maxWidth)
		.background { background }
		.accessibilityElement(children: .contain)
		.accessibilityAction(.escape, onCollapse)
		.accessibilityIdentifier("timeTravel.dock")
	}

	private var grabber: some View {
		Button(action: onCollapse) {
			Capsule()
				.fill(.secondary)
				.frame(width: 36, height: 5)
				.frame(maxWidth: .infinity, minHeight: 20)
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text("Collapse"))
		.accessibilityIdentifier("timeTravel.grabber")
	}

	private var header: some View {
		HStack(spacing: 10) {
			Button(action: onPickDate) {
				VStack(alignment: .leading, spacing: 1) {
					Text(TimeTravelFormat.date(currentDay, locale: locale, calendar: calendar))
						.font(.title3.bold())
						.monospacedDigit()
						.foregroundStyle(isShifted ? TimeTravelAccent.amberInk(for: colorScheme) : TimeTravelAccent.cyanInk(for: colorScheme))
					Text(TimeTravelFormat.relative(currentDay, today: today, locale: locale, calendar: calendar))
						.font(.subheadline)
						.foregroundStyle(.secondary)
				}
				.lineLimit(1)
				.minimumScaleFactor(0.8)
				.contentShape(Rectangle())
			}
			.buttonStyle(.plain)
			.accessibilityHint(Text("Opens the calendar"))
			.accessibilityIdentifier("timeTravel.date")
			Spacer(minLength: 8)
			if isShifted {
				Button(action: onToday) {
					Text("Today")
						.font(.headline)
						.foregroundStyle(TimeTravelAccent.onCyan)
						.padding(.horizontal, 14)
						.frame(minHeight: 36)
						.background(Capsule().fill(TimeTravelAccent.cyan))
						.contentShape(Capsule())
				}
				.buttonStyle(.plain)
				.transition(.opacity.combined(with: .scale(scale: 0.9)))
				.accessibilityIdentifier("timeTravel.today")
			}
			Button(action: onCollapse) {
				Image(systemName: "chevron.down")
					.font(.headline)
					.frame(width: 36, height: 36)
					.background(Circle().fill(.primary.opacity(0.08)))
					.contentShape(Circle())
			}
			.buttonStyle(.plain)
			.accessibilityLabel(Text("Collapse"))
			.accessibilityIdentifier("timeTravel.collapse")
		}
		.dynamicTypeSize(...DynamicTypeSize.accessibility1)
		.animation(.easeInOut(duration: 0.2), value: isShifted)
	}

	private var background: some View {
		TimeTravelGlass(shape: Self.shape)
			.contentShape(Self.shape)
			.onTapGesture {}
			.highPriorityGesture(collapseDrag)
	}

	private var collapseDrag: some Gesture {
		DragGesture(minimumDistance: 12).onEnded { drag in
			if drag.translation.height > 30, drag.translation.height > abs(drag.translation.width) { onCollapse() }
		}
	}
}

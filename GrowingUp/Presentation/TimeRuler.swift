import Core
import SwiftUI

struct TimeRuler: View {
	let scale: TimeRulerScale
	let currentDay: CalendarDay
	let today: CalendarDay
	let birthDay: CalendarDay?
	let marks: [TimeRulerMark]
	let isShifted: Bool
	let isActive: Bool
	let onSelect: (CalendarDay) -> Void
	let onToday: () -> Void
	let onPickDate: () -> Void
	private static let needleOverhang: CGFloat = 6
	@State private var isScrubbing = false
	@Environment(\.haptics)
	private var haptics
	@Environment(\.dynamicTypeSize)
	private var dynamicTypeSize
	@Environment(\.colorScheme)
	private var colorScheme
	@Environment(\.locale)
	private var locale
	@Environment(\.calendar)
	private var calendar

	var body: some View {
		VStack(spacing: 10) {
			ZStack(alignment: .top) {
				TimeRulerDayTrack(
					scale: scale, currentDay: currentDay, today: today, birthDay: birthDay, marks: marks, isShifted: isShifted,
					isDriving: isDriving, onScrub: { select($0, isScrub: true) }, onJump: { select($0) }
				)
				.padding(.top, Self.needleOverhang)
				Capsule()
					.fill(isShifted ? TimeTravelAccent.amber : TimeTravelAccent.cyanInk(for: colorScheme))
					.frame(width: 2.5, height: Self.needleOverhang + 12)
					.allowsHitTesting(false)
			}
			.mask {
				LinearGradient(
					stops: [
						.init(color: .clear, location: 0), .init(color: .black, location: 0.08), .init(color: .black, location: 0.92),
						.init(color: .clear, location: 1)
					], startPoint: .leading, endPoint: .trailing)
			}
			.accessibilityElement(children: .ignore)
			.accessibilityLabel(Text("Date"))
			.accessibilityValue(Text(accessibilityValue))
			.accessibilityAdjustableAction { direction in
				switch direction {
				case .increment: select(currentDay.adding(months: 1, preservingDay: currentDay.day))
				case .decrement: select(currentDay.adding(months: -1, preservingDay: currentDay.day))
				@unknown default: break
				}
			}
			.accessibilityActions { accessibilityActions }
			.accessibilityIdentifier("timeTravel.ruler")
			if usesDayButtons { dayButtons }
		}
		.onChange(of: isActive) { _, active in
			if !active { isScrubbing = false }
		}
	}

	private var isDriving: Binding<Bool> {
		Binding(
			get: { isScrubbing },
			set: { driving in isScrubbing = driving && isActive })
	}

	private var usesDayButtons: Bool { dynamicTypeSize >= .accessibility2 }

	private var accessibilityValue: String {
		let date = TimeTravelFormat.longDate(currentDay, locale: locale, calendar: calendar)
		return "\(date), \(TimeTravelFormat.relative(currentDay, today: today, locale: locale, calendar: calendar))"
	}

	@ViewBuilder private var accessibilityActions: some View {
		Button("−1 day") { select(currentDay.adding(days: -1)) }
		Button("+1 day") { select(currentDay.adding(days: 1)) }
		if let previous = photoDays.last(where: { $0 < currentDay }) {
			Button("Previous photo") { select(previous) }
		}
		if let next = photoDays.first(where: { $0 > currentDay }) {
			Button("Next photo") { select(next) }
		}
		if isShifted {
			Button("Today") {
				isScrubbing = false
				onToday()
			}
		}
		Button("Pick date") {
			isScrubbing = false
			onPickDate()
		}
	}

	private var dayButtons: some View {
		HStack {
			Button("−1 day") { select(currentDay.adding(days: -1)) }
				.disabled(currentDay <= scale.range.lowerBound)
				.accessibilityIdentifier("timeTravel.previousDay")
			Spacer(minLength: 12)
			Button("+1 day") { select(currentDay.adding(days: 1)) }
				.disabled(currentDay >= scale.range.upperBound)
				.accessibilityIdentifier("timeTravel.nextDay")
		}
		.font(.headline)
		.modifier(GlassCapsuleButtonChrome(prominent: false))
		.lineLimit(1)
		.minimumScaleFactor(0.75)
		.dynamicTypeSize(...DynamicTypeSize.accessibility2)
	}

	private var photoDays: [CalendarDay] {
		marks.filter { !$0.isBirthday }.map(\.day)
	}

	private func select(_ day: CalendarDay, isScrub: Bool = false) {
		if !isScrub { isScrubbing = false }
		let target = scale.clamped(day)
		guard target != currentDay else { return }
		haptics.play(feedback(from: currentDay, to: target))
		onSelect(target)
	}

	private func feedback(from old: CalendarDay, to new: CalendarDay) -> HapticEvent {
		let passed = min(old, new)...max(old, new)
		func passes(_ day: CalendarDay) -> Bool { day != old && passed.contains(day) }
		if passes(today) { return .timeRulerToday }
		if marks.contains(where: { $0.isBirthday && passes($0.day) }) { return .timeRulerBirthday }
		if marks.contains(where: { !$0.isBirthday && passes($0.day) }) { return .timeRulerPhoto }
		return .timeRulerStep
	}
}

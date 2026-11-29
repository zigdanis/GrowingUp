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
	let onSelect: (_ day: CalendarDay, _ persist: Bool) -> Void
	let onSettle: () -> Void
	let onToday: () -> Void
	let onPickDate: () -> Void
	@State private var driver: TimeRulerDriver?
	@State private var preservedDay = 1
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
				VStack(spacing: 2) {
					TimeRulerMonthTrack(
						scale: scale, currentDay: currentDay, preservedDay: preservedDay, today: today, birthDay: birthDay, marks: marks,
						followsInstantly: driver == .day, isDriving: isDriving(.month), onScrub: { select($0, persist: false) },
						onJump: { select($0) })
					if !usesDayButtons {
						TimeRulerDayTrack(
							scale: scale, currentDay: currentDay, today: today, birthDay: birthDay, marks: marks, isShifted: isShifted,
							followsInstantly: driver == .month, isDriving: isDriving(.day), onScrub: { select($0, persist: false) },
							onJump: { select($0) })
					}
				}
				Capsule()
					.fill(isShifted ? TimeTravelAccent.amber : TimeTravelAccent.cyanInk(for: colorScheme))
					.frame(width: 2.5, height: TimeRulerMonthTrack.height + (usesDayButtons ? 0 : 14))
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
				case .increment: select(currentDay.adding(months: 1, preservingDay: preservedDay))
				case .decrement: select(currentDay.adding(months: -1, preservingDay: preservedDay))
				@unknown default: break
				}
			}
			.accessibilityActions { accessibilityActions }
			.accessibilityIdentifier("timeTravel.ruler")
			if usesDayButtons { dayButtons }
		}
		.onChange(of: currentDay, initial: true) { _, day in
			if driver != .month { preservedDay = day.day }
		}
		.onChange(of: driver != nil) { _, isDriving in
			if !isDriving, isActive { onSettle() }
		}
		.onChange(of: isActive) { _, active in
			if !active { driver = nil }
		}
		.onDisappear {
			if isActive, driver != nil { onSettle() }
		}
	}

	private func isDriving(_ scale: TimeRulerDriver) -> Binding<Bool> {
		Binding(
			get: { driver == scale },
			set: { driving in
				if driving {
					guard isActive else { return }
					driver = scale
				} else if driver == scale {
					driver = nil
				}
			})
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
				driver = nil
				onToday()
			}
		}
		Button("Pick date") {
			driver = nil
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

	private func select(_ day: CalendarDay, persist: Bool = true) {
		if persist { driver = nil }
		let target = scale.clamped(day)
		guard target != currentDay else { return }
		haptics.play(feedback(from: currentDay, to: target))
		onSelect(target, persist)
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

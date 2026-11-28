import Core
import SwiftUI

/// The dock's two-scale ruler under a fixed needle: months and years above, to fly through years, and days below, to land
/// on one. Both scales show the same day; the one being dragged sets it and the other follows. Touching one while the
/// other still flings hands the day to the one touched; see `TimeRulerDriver`. The needle is cyan in the present and
/// amber on any other day.
///
/// Passing a month or a day ticks, a photo knocks softly, a birthday firmly and today with a detent, yet nothing pulls
/// the ruler back to today: the "Today" button returns there at once. VoiceOver adjusts the day a month at a time, with
/// actions for single days, photos, today and the calendar. At the largest text sizes, buttons step a day in place of
/// the day scale.
///
/// Once the ruler is no longer active, as after "Today", "Collapse" or with the calendar open over it, a fling still
/// decelerating stops where it is and moves the day no more, and nothing it passed through is written.
struct TimeRuler: View {
	let scale: TimeRulerScale
	let currentDay: CalendarDay
	let today: CalendarDay
	/// The person's day of birth on their page, before which the ticks are pale; nil in the mosaic.
	let birthDay: CalendarDay?
	let marks: [TimeRulerMark]
	let isShifted: Bool
	/// Whether the ruler sets the day: false once its dock folds or the calendar opens over it.
	let isActive: Bool
	/// Moves to a day; `persist` is false while a scale is being dragged, whose day `onSettle` writes once it rests.
	let onSelect: (_ day: CalendarDay, _ persist: Bool) -> Void
	/// A drag along either scale has come to rest.
	let onSettle: () -> Void
	let onToday: () -> Void
	let onPickDate: () -> Void
	/// The scale setting the day; nil while neither moves.
	@State private var driver: TimeRulerDriver?
	/// The day of the month the month scale keeps, even through shorter months.
	@State private var preservedDay: Int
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

	init(
		scale: TimeRulerScale, currentDay: CalendarDay, today: CalendarDay, birthDay: CalendarDay?, marks: [TimeRulerMark],
		isShifted: Bool, isActive: Bool, onSelect: @escaping (_ day: CalendarDay, _ persist: Bool) -> Void,
		onSettle: @escaping () -> Void, onToday: @escaping () -> Void, onPickDate: @escaping () -> Void
	) {
		self.scale = scale
		self.currentDay = currentDay
		self.today = today
		self.birthDay = birthDay
		self.marks = marks
		self.isShifted = isShifted
		self.isActive = isActive
		self.onSelect = onSelect
		self.onSettle = onSettle
		self.onToday = onToday
		self.onPickDate = onPickDate
		_preservedDay = State(initialValue: currentDay.day)
	}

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
			// The scales fade out at their ends rather than stopping at an edge.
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
				case .increment: select(currentDay.adding(months: 1, preservingDay: preservedDay, calendar: calendar))
				case .decrement: select(currentDay.adding(months: -1, preservingDay: preservedDay, calendar: calendar))
				@unknown default: break
				}
			}
			.accessibilityActions { accessibilityActions }
			.accessibilityIdentifier("timeTravel.ruler")
			if usesDayButtons { dayButtons }
		}
		.onChange(of: currentDay) { _, day in
			// A drag along the months keeps its day of the month; any other move starts from the day it lands on.
			if driver != .month { preservedDay = day.day }
		}
		// The day a drag moved through is written once, where it comes to rest; a hand-over keeps it moving, and a drag the
		// ruler let go of when it stopped being active writes nothing.
		.onChange(of: driver != nil) { _, isDriving in
			if !isDriving, isActive { onSettle() }
		}
		// "Today", "Collapse" and the calendar stop a fling at once, so it can't move the day they set or leave behind.
		.onChange(of: isActive) { _, active in
			if !active { driver = nil }
		}
		// A ruler that goes while a drag or fling still sets the day keeps the day it reached.
		.onDisappear {
			if isActive, driver != nil { onSettle() }
		}
	}

	/// Whether `scale` sets the day: setting it true hands the day to `scale`, and false lets go only while it holds it,
	/// so a scale that lost the day to the other one cannot take it from it again.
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

	/// Whether the text is too large for the day scale's numbers, which give way to buttons.
	private var usesDayButtons: Bool { dynamicTypeSize >= .accessibility2 }

	private var accessibilityValue: String {
		let date = TimeTravelFormat.longDate(currentDay, locale: locale, calendar: calendar)
		return "\(date), \(TimeTravelFormat.relative(currentDay, today: today, locale: locale, calendar: calendar))"
	}

	@ViewBuilder private var accessibilityActions: some View {
		Button("−1 day") { select(currentDay.adding(days: -1, calendar: calendar)) }
		Button("+1 day") { select(currentDay.adding(days: 1, calendar: calendar)) }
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

	/// In place of the day scale at the largest text sizes: a day back and a day on, each off at its end of the range.
	private var dayButtons: some View {
		HStack {
			Button("−1 day") { select(currentDay.adding(days: -1, calendar: calendar)) }
				.disabled(currentDay <= scale.range.lowerBound)
				.accessibilityIdentifier("timeTravel.previousDay")
			Spacer(minLength: 12)
			Button("+1 day") { select(currentDay.adding(days: 1, calendar: calendar)) }
				.disabled(currentDay >= scale.range.upperBound)
				.accessibilityIdentifier("timeTravel.nextDay")
		}
		.font(.headline)
		.modifier(GlassCapsuleButtonChrome(prominent: false))
		.lineLimit(1)
		.minimumScaleFactor(0.75)
		// Larger still, the two would no longer fit side by side in the dock.
		.dynamicTypeSize(...DynamicTypeSize.accessibility2)
	}

	/// The days of the photos on the ruler, earliest first.
	private var photoDays: [CalendarDay] {
		marks.filter { !$0.isBirthday }.map(\.day)
	}

	/// Moves to `day`, kept within the range, and plays what the move passed: today, a birthday, a photo or a step. A drag
	/// passes `persist` false, so its frames are not written one by one; any other move, such as a tap or a VoiceOver
	/// action, also stops a fling still decelerating, whose next frame would otherwise undo the jump.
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

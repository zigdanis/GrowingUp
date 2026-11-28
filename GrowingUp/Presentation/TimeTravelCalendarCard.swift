import Core
import SwiftUI

/// The system calendar in a card centred over a dim layer, opened from the dock's date, for landing on an exact day or
/// jumping decades: its month and year wheel takes two taps to a grandparent's childhood. It keeps to the ruler's range;
/// a tap outside the card or Done closes it.
struct TimeTravelCalendarCard: View {
	let currentDay: CalendarDay
	let range: ClosedRange<CalendarDay>
	let onSelect: (CalendarDay) -> Void
	let onDismiss: () -> Void
	@Environment(\.calendar)
	private var calendar
	@Environment(\.colorScheme)
	private var colorScheme

	var body: some View {
		ZStack {
			Color.black.opacity(0.35)
				.ignoresSafeArea()
				.contentShape(Rectangle())
				.onTapGesture(perform: onDismiss)
				.accessibilityHidden(true)
			card
				.padding(24)
				.frame(maxWidth: 440)
		}
	}

	private var card: some View {
		VStack(spacing: 4) {
			DatePicker("Date", selection: selection, in: dates, displayedComponents: .date)
				.datePickerStyle(.graphical)
				.labelsHidden()
				.tint(TimeTravelAccent.amberInk(for: colorScheme))
				.accessibilityIdentifier("timeTravel.calendar.picker")
			Button("Done", action: onDismiss)
				.font(.headline)
				.frame(maxWidth: .infinity, alignment: .trailing)
				.padding(.horizontal, 8)
				.accessibilityIdentifier("timeTravel.calendar.done")
		}
		.padding(12)
		.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
		.shadow(color: .black.opacity(0.4), radius: 30, y: 10)
		.accessibilityElement(children: .contain)
		.accessibilityAddTraits(.isModal)
		.accessibilityAction(.escape, onDismiss)
		.accessibilityIdentifier("timeTravel.calendar")
	}

	/// The ruler's range as instants the picker understands; the last day reaches to its last second, so a day whose
	/// midnight a daylight saving change skips is still within it.
	private var dates: ClosedRange<Date> {
		range.lowerBound.startOfDay(in: calendar)...range.upperBound.endOfDay(in: calendar)
	}

	private var selection: Binding<Date> {
		Binding(
			get: { currentDay.startOfDay(in: calendar) },
			set: { onSelect(CalendarDay(date: $0, calendar: calendar)) })
	}
}

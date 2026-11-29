import Core
import SwiftUI

/// The system calendar in a card centred over a dim layer over a whole screen, the mosaic or the viewer, while `isShown`:
/// opened from the dock's date, for landing on an exact day or jumping decades, as its month and year wheel takes two
/// taps to a grandparent's childhood. It keeps to the ruler's range; a tap outside the card or Done closes it.
struct TimeTravelCalendarOverlay: ViewModifier {
	let presenter: PeoplePresenter
	@Binding var isShown: Bool
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.calendar)
	private var calendar
	@Environment(\.colorScheme)
	private var colorScheme

	func body(content: Content) -> some View {
		content
			.overlay {
				if isShown, let range = presenter.referenceRange {
					ZStack {
						Color.black.opacity(0.35)
							.ignoresSafeArea()
							.contentShape(Rectangle())
							.onTapGesture(perform: dismiss)
							.accessibilityHidden(true)
						card(range: range, currentDay: presenter.referenceClock.currentDay)
							.padding(24)
							.frame(maxWidth: 440)
					}
					.transition(.opacity)
				}
			}
			.animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isShown)
	}

	private func card(range: ClosedRange<CalendarDay>, currentDay: CalendarDay) -> some View {
		VStack(spacing: 4) {
			// The last day reaches to its last second, so a day whose midnight a daylight saving change skips is still within it.
			DatePicker(
				"Date", selection: selection(from: currentDay),
				in: range.lowerBound.startOfDay(in: calendar)...range.upperBound.endOfDay(in: calendar), displayedComponents: .date
			)
			.datePickerStyle(.graphical)
			.labelsHidden()
			.tint(TimeTravelAccent.amberInk(for: colorScheme))
			.accessibilityIdentifier("timeTravel.calendar.picker")
			Button("Done", action: dismiss)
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
		.accessibilityAction(.escape, dismiss)
		.accessibilityIdentifier("timeTravel.calendar")
	}

	private func selection(from currentDay: CalendarDay) -> Binding<Date> {
		Binding(
			get: { currentDay.startOfDay(in: calendar) },
			set: { presenter.setReferenceDay(CalendarDay(date: $0, calendar: calendar)) })
	}

	private func dismiss() {
		isShown = false
	}
}

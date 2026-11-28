import Core
import SwiftUI

/// The folded time ruler on another day: an amber capsule with the day, which opens the dock again, and a cyan "Today"
/// beside it that returns to the present. Amber means "not today" and nothing else, so the shifted day can never hide.
///
/// After a launch on another day, the capsule pulses once and a pill above it says whether the day is past or future,
/// for a few seconds; VoiceOver announces it instead of showing it. The reminder is spent the moment it starts, so no
/// other capsule repeats it, and it stops wherever it is when the capsule goes away.
struct TimeTravelCapsule: View {
	let day: CalendarDay
	let today: CalendarDay
	/// Whether the app launched on this day, which the capsule points out once.
	let showsRelaunchReminder: Bool
	let onOpen: () -> Void
	let onToday: () -> Void
	let onAcknowledgeRelaunch: () -> Void
	@State private var isPulsing = false
	@State private var showsReminder = false
	/// The reminder under way, which outlives the acknowledgement that clears `showsRelaunchReminder`.
	@State private var reminder: UUID?
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.locale)
	private var locale
	@Environment(\.calendar)
	private var calendar

	var body: some View {
		HStack(spacing: 8) {
			Button(action: onOpen) {
				Label {
					Text(TimeTravelFormat.date(day, locale: locale, calendar: calendar))
						.monospacedDigit()
				} icon: {
					Image(systemName: "clock")
				}
				.foregroundStyle(TimeTravelAccent.onAmber)
				.padding(.horizontal, 16)
				.frame(minHeight: 44)
				.background(Capsule().fill(TimeTravelAccent.amber))
				.contentShape(Capsule())
			}
			.buttonStyle(.plain)
			.scaleEffect(isPulsing ? 1.07 : 1)
			.accessibilityLabel(Text("Date"))
			.accessibilityValue(Text(TimeTravelFormat.longDate(day, locale: locale, calendar: calendar)))
			.accessibilityHint(Text("Opens the time ruler"))
			.accessibilityIdentifier("timeTravel.capsule")
			Button(action: onToday) {
				Text("Today")
					.foregroundStyle(TimeTravelAccent.onCyan)
					.padding(.horizontal, 16)
					.frame(minHeight: 44)
					.background(Capsule().fill(TimeTravelAccent.cyan))
					.contentShape(Capsule())
			}
			.buttonStyle(.plain)
			.accessibilityIdentifier("timeTravel.today")
		}
		.font(.headline)
		.lineLimit(1)
		.dynamicTypeSize(...DynamicTypeSize.accessibility1)
		.accessibilityShowsLargeContentViewer()
		.shadow(color: .black.opacity(0.25), radius: 10, y: 4)
		.overlay(alignment: .top) {
			if showsReminder {
				(day < today ? Text("Showing a past date") : Text("Showing a future date"))
					.font(.footnote.weight(.semibold))
					.foregroundStyle(TimeTravelAccent.onAmber)
					.padding(.horizontal, 12)
					.padding(.vertical, 6)
					.background(Capsule().fill(TimeTravelAccent.amber.opacity(0.92)))
					.fixedSize()
					.offset(y: -40)
					.transition(.opacity.combined(with: .move(edge: .bottom)))
					.accessibilityHidden(true)
			}
		}
		.onChange(of: showsRelaunchReminder, initial: true) { _, shows in
			guard shows else { return }
			// Spent at once: whatever happens to this capsule, the reminder never plays twice.
			onAcknowledgeRelaunch()
			reminder = UUID()
		}
		.task(id: reminder) { await remind() }
	}

	/// Points out the day the app launched on, once: a pulse and the pill, which a cancellation takes away at once.
	private func remind() async {
		guard reminder != nil else { return }
		let date = TimeTravelFormat.longDate(day, locale: locale, calendar: calendar)
		AccessibilityNotification.Announcement(String(localized: "Showing ages on \(date). Today returns to the present.", locale: locale))
			.post()
		withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { showsReminder = true }
		do {
			if !reduceMotion {
				for _ in 0..<2 {
					withAnimation(.easeInOut(duration: 0.35)) { isPulsing = true }
					try await Task.sleep(for: .seconds(0.35))
					withAnimation(.easeInOut(duration: 0.35)) { isPulsing = false }
					try await Task.sleep(for: .seconds(0.35))
				}
			}
			try await Task.sleep(for: .seconds(reduceMotion ? 5 : 3.6))
			withAnimation(reduceMotion ? nil : .easeIn(duration: 0.3)) { showsReminder = false }
		} catch {
			isPulsing = false
			showsReminder = false
		}
	}
}

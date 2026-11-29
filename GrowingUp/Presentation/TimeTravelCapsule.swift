import Core
import SwiftUI

struct TimeTravelCapsule: View {
	let day: CalendarDay
	let today: CalendarDay
	let showsRelaunchReminder: Bool
	let onOpen: () -> Void
	let onToday: () -> Void
	let onAcknowledgeRelaunch: () -> Void
	@State private var isPulsing = false
	@State private var showsReminder = false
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
			onAcknowledgeRelaunch()
			reminder = UUID()
		}
		.task(id: reminder) { await remind() }
	}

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

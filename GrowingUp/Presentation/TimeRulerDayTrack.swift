import Core
import SwiftUI

/// The time ruler's fine scale: days 15 pt apart, numbered, the 1st of a month named after it, a dot under a day with a
/// photo and a cyan diamond on a birthday. The day under the needle is highlighted, today is cyan, and a tap on a day
/// moves to it.
struct TimeRulerDayTrack: View {
	static let height: CGFloat = 44

	let scale: TimeRulerScale
	let currentDay: CalendarDay
	let today: CalendarDay
	/// The person's day of birth on their page, before which the days are pale; nil in the mosaic.
	let birthDay: CalendarDay?
	let marks: [TimeRulerMark]
	let isShifted: Bool
	let followsInstantly: Bool
	@Binding var isDriving: Bool
	let onScrub: (CalendarDay) -> Void
	let onJump: (CalendarDay) -> Void
	@Environment(\.colorScheme)
	private var colorScheme
	@Environment(\.locale)
	private var locale
	@Environment(\.calendar)
	private var calendar

	var body: some View {
		TimeRulerTrack(
			length: scale.dayLength, target: scale.dayOffset(of: currentDay), day: currentDay, followsInstantly: followsInstantly,
			isDriving: $isDriving, settle: { [scale] in scale.settledDayOffset($0) }, onScrub: { onScrub(scale.day(atDayOffset: $0)) },
			onTap: { offset, _ in onJump(scale.day(atDayOffset: offset)) },
			ticks: { offset in
				Canvas { context, size in draw(in: &context, size: size, offset: offset) }
			}
		)
		.frame(height: Self.height)
	}

	// MARK: - Drawing

	private var ink: Color { colorScheme == .dark ? .white : .black }

	private func draw(in context: inout GraphicsContext, size: CGSize, offset: CGFloat) {
		let origin = size.width / 2 - offset
		let first = max(Int(((offset - size.width / 2) / TimeRulerScale.dayWidth).rounded(.down)) - 1, 0)
		let last = min(Int(((offset + size.width / 2) / TimeRulerScale.dayWidth).rounded(.up)) + 1, scale.dayCount - 1)
		guard first <= last else { return }
		let highlight = isShifted ? TimeTravelAccent.amberInk(for: colorScheme) : TimeTravelAccent.cyanInk(for: colorScheme)
		for index in first...last {
			let day = scale.day(atIndex: index)
			let tickX = origin + CGFloat(index) * TimeRulerScale.dayWidth
			let opacity = opacity(of: day)
			var tick = Path()
			tick.move(to: CGPoint(x: tickX, y: 0))
			tick.addLine(to: CGPoint(x: tickX, y: day.day == 1 ? 11 : 6))
			context.stroke(tick, with: .color(ink.opacity(opacity)), lineWidth: day.day == 1 ? 1.5 : 1)
			if day == currentDay {
				let plate = Path(roundedRect: CGRect(x: tickX - 12, y: 12, width: 24, height: 17), cornerRadius: 5)
				context.fill(plate, with: .color(highlight.opacity(0.22)))
			}
			if let label = label(for: day, opacity: opacity, highlight: highlight) {
				context.draw(context.resolve(label), at: CGPoint(x: tickX, y: 20.5), anchor: .center)
			}
		}
		drawMarks(in: &context, origin: origin, indices: first...last)
	}

	/// The day's number, or the month's short name on its 1st; the next two days give it room.
	private func label(for day: CalendarDay, opacity: Double, highlight: Color) -> Text? {
		let isCurrent = day == currentDay
		guard day.day == 1 || !(2...3).contains(day.day) || isCurrent else { return nil }
		// The ruler's days are Gregorian, so the month is named on the Gregorian calendar whatever the device's calendar.
		let text = day.day == 1 && !isCurrent ? TimeTravelFormat.shortMonth(day, locale: locale, calendar: calendar) : String(day.day)
		let color: Color = isCurrent ? highlight : day == today ? TimeTravelAccent.cyanInk(for: colorScheme) : ink.opacity(min(opacity + 0.3, 1))
		return Text(verbatim: text)
			.font(.system(size: 10, weight: isCurrent || day.day == 1 ? .bold : .medium).monospacedDigit())
			.foregroundStyle(color)
	}

	private func drawMarks(in context: inout GraphicsContext, origin: CGFloat, indices: ClosedRange<Int>) {
		for mark in marks {
			let index = scale.dayIndex(of: mark.day)
			guard indices.contains(index) else { continue }
			let point = CGPoint(x: origin + CGFloat(index) * TimeRulerScale.dayWidth, y: 36)
			if mark.isBirthday {
				context.fill(TimeRulerMonthTrack.diamond(at: point, size: 7), with: .color(TimeTravelAccent.cyanInk(for: colorScheme)))
			} else {
				let radius: CGFloat = mark.isActive ? 3 : 2.2
				let dot = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
				if mark.isExact {
					context.fill(dot, with: .color(ink.opacity(0.9)))
				} else {
					context.stroke(dot, with: .color(ink.opacity(0.9)), lineWidth: 1.1)
				}
			}
		}
	}

	/// Days before the day of birth and after today are pale.
	private func opacity(of day: CalendarDay) -> Double {
		if let birthDay, day < birthDay { return 0.2 }
		return day > today ? 0.32 : 0.6
	}
}

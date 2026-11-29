import Core
import SwiftUI

/// The time ruler's coarse scale: months 10 pt apart, each year's tick taller and labelled, today's cyan mark, photos as
/// dots or rings and days of birth as cyan diamonds. Ticks before the person was born and after today are pale. A drag
/// keeps the day of the month, as a date picker's wheel does; a tap on a mark moves to its day.
struct TimeRulerMonthTrack: View {
	static let height: CGFloat = 44
	/// How close to a mark a tap counts as a tap on it: under half a month, so a tap beside a mark still picks its month.
	private static let markReach: CGFloat = 4.5
	/// The band of the scale the marks lie in, below the ticks; a tap above it, among the ticks and year labels, always
	/// picks a month.
	private static let markBand: ClosedRange<CGFloat> = 28...height
	/// Where the marks lie across the scale.
	private static let markY: CGFloat = 37

	let scale: TimeRulerScale
	let currentDay: CalendarDay
	/// The day of the month a drag keeps, even through shorter months.
	let preservedDay: Int
	let today: CalendarDay
	/// The person's day of birth on their page, before which the ticks are pale; nil in the mosaic.
	let birthDay: CalendarDay?
	let marks: [TimeRulerMark]
	let followsInstantly: Bool
	@Binding var isDriving: Bool
	let onScrub: (CalendarDay) -> Void
	let onJump: (CalendarDay) -> Void
	@Environment(\.colorScheme)
	private var colorScheme

	var body: some View {
		TimeRulerTrack(
			length: scale.monthLength, target: scale.monthOffset(of: currentDay), day: currentDay, followsInstantly: followsInstantly,
			isDriving: $isDriving, settle: { [scale, preservedDay] in scale.settledMonthOffset($0, preservingDay: preservedDay) },
			onScrub: { onScrub(scale.day(atMonthOffset: $0, preservingDay: preservedDay)) }, onTap: tap,
			ticks: { offset in
				Canvas { context, size in draw(in: &context, size: size, offset: offset) }
			}
		)
		.frame(height: Self.height)
	}

	/// A tap on a photo or a day of birth, in the band the marks lie in, moves to its day; anywhere else, to that month.
	private func tap(at offset: CGFloat, across height: CGFloat) {
		let reachable = Self.markBand.contains(height) ? marks.filter { !$0.isBirthday || $0.isBirth } : []
		let nearest = reachable.min { abs(scale.monthOffset(of: $0.day) - offset) < abs(scale.monthOffset(of: $1.day) - offset) }
		if let nearest, abs(scale.monthOffset(of: nearest.day) - offset) <= Self.markReach {
			onJump(nearest.day)
		} else {
			onJump(scale.day(atMonthOffset: offset, preservingDay: preservedDay))
		}
	}

	// MARK: - Drawing

	private var ink: Color { colorScheme == .dark ? .white : .black }

	private func draw(in context: inout GraphicsContext, size: CGSize, offset: CGFloat) {
		let origin = size.width / 2 - offset
		let visible = (offset - size.width / 2 - Self.markReach)...(offset + size.width / 2 + Self.markReach)
		drawTicks(in: &context, origin: origin, visible: visible)
		let todayX = scale.monthOffset(of: today)
		if visible.contains(todayX) {
			var path = Path()
			path.move(to: CGPoint(x: origin + todayX, y: 8))
			path.addLine(to: CGPoint(x: origin + todayX, y: 30))
			context.stroke(path, with: .color(TimeTravelAccent.cyanInk(for: colorScheme)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
		}
		for mark in marks where !mark.isBirthday || mark.isBirth {
			let position = scale.monthOffset(of: mark.day)
			guard visible.contains(position) else { continue }
			drawMark(mark, at: CGPoint(x: origin + position, y: Self.markY), in: &context)
		}
	}

	private func drawTicks(in context: inout GraphicsContext, origin: CGFloat, visible: ClosedRange<CGFloat>) {
		let first = max(Int((visible.lowerBound / TimeRulerScale.monthWidth).rounded(.down)), 0)
		let last = min(Int((visible.upperBound / TimeRulerScale.monthWidth).rounded(.up)), scale.monthCount)
		guard first <= last else { return }
		for index in first...last {
			let tickX = origin + CGFloat(index) * TimeRulerScale.monthWidth
			let (year, month) = scale.month(at: index)
			let isYear = month == 1
			let opacity = tickOpacity(of: CalendarDay(year: year, month: month, day: 1))
			var path = Path()
			path.move(to: CGPoint(x: tickX, y: isYear ? 12 : 21))
			path.addLine(to: CGPoint(x: tickX, y: 29))
			context.stroke(path, with: .color(ink.opacity(opacity)), lineWidth: isYear ? 1.5 : 1)
			// The tick after the last month closes the scale; a year starting there lies past the range and gets no label.
			guard isYear, index < scale.monthCount else { continue }
			let label = Text(verbatim: String(year))
				.font(.system(size: 11, weight: .semibold).monospacedDigit())
				.foregroundStyle(ink.opacity(min(opacity + 0.25, 1)))
			context.draw(context.resolve(label), at: CGPoint(x: tickX + 3, y: 6), anchor: .leading)
		}
	}

	/// Ticks before the day of birth and after today are pale.
	private func tickOpacity(of day: CalendarDay) -> Double {
		if let birthDay, day < CalendarDay(year: birthDay.year, month: birthDay.month, day: 1) { return 0.18 }
		return day > today ? 0.3 : 0.55
	}

	private func drawMark(_ mark: TimeRulerMark, at point: CGPoint, in context: inout GraphicsContext) {
		if mark.isBirthday {
			context.fill(Self.diamond(at: point, size: 7), with: .color(TimeTravelAccent.cyanInk(for: colorScheme)))
			return
		}
		if mark.isActive {
			context.fill(Path(ellipseIn: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)), with: .color(ink.opacity(0.22)))
		}
		let radius: CGFloat = mark.isActive ? 3.5 : 2.5
		let dot = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
		if mark.isExact {
			context.fill(dot, with: .color(ink.opacity(0.9)))
		} else {
			context.stroke(dot, with: .color(ink.opacity(0.9)), lineWidth: 1.2)
			var span = Path()
			span.move(to: CGPoint(x: point.x + radius + 1, y: point.y))
			span.addLine(to: CGPoint(x: point.x + CGFloat(mark.spanDays) / 30.44 * TimeRulerScale.monthWidth, y: point.y))
			context.stroke(span, with: .color(ink.opacity(0.35)), lineWidth: 1)
		}
	}

	static func diamond(at point: CGPoint, size: CGFloat) -> Path {
		var path = Path()
		path.move(to: CGPoint(x: point.x, y: point.y - size / 2))
		path.addLine(to: CGPoint(x: point.x + size / 2, y: point.y))
		path.addLine(to: CGPoint(x: point.x, y: point.y + size / 2))
		path.addLine(to: CGPoint(x: point.x - size / 2, y: point.y))
		path.closeSubpath()
		return path
	}
}

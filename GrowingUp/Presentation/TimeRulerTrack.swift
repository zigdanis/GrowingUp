import Core
import SwiftUI

struct TimeRulerTrack<Ticks: View>: View {
	let length: CGFloat
	let target: CGFloat
	let day: CalendarDay
	let followsInstantly: Bool
	@Binding var isDriving: Bool
	let settle: (CGFloat) -> CGFloat
	let onScrub: (CGFloat) -> Void
	let onTap: (_ offset: CGFloat, _ y: CGFloat) -> Void
	let ticks: (CGFloat) -> Ticks
	@State private var position: ScrollPosition
	@State private var offset: CGFloat
	@State private var followedDay: CalendarDay
	@State private var isDecelerating = false
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	init(
		length: CGFloat, target: CGFloat, day: CalendarDay, followsInstantly: Bool, isDriving: Binding<Bool>,
		settle: @escaping (CGFloat) -> CGFloat, onScrub: @escaping (CGFloat) -> Void,
		onTap: @escaping (_ offset: CGFloat, _ y: CGFloat) -> Void, @ViewBuilder ticks: @escaping (CGFloat) -> Ticks
	) {
		self.length = length
		self.target = target
		self.day = day
		self.followsInstantly = followsInstantly
		_isDriving = isDriving
		self.settle = settle
		self.onScrub = onScrub
		self.onTap = onTap
		self.ticks = ticks
		_position = State(initialValue: ScrollPosition(point: CGPoint(x: target, y: 0)))
		_offset = State(initialValue: target)
		_followedDay = State(initialValue: day)
	}

	var body: some View {
		GeometryReader { geometry in
			let width = geometry.size.width
			ScrollView(.horizontal) {
				Color.clear
					.frame(width: length + width, height: geometry.size.height)
					.contentShape(Rectangle())
					.onTapGesture(coordinateSpace: .local) { location in onTap(location.x - width / 2, location.y) }
			}
			.scrollIndicators(.hidden)
			.scrollPosition($position)
			.scrollTargetBehavior(TimeRulerSnapping(settle: settle))
			.onScrollGeometryChange(
				// From the content's own start, whatever inset the system adds before it.
				for: CGFloat.self, of: { $0.contentOffset.x + $0.contentInsets.leading },
				action: { _, newOffset in
					offset = newOffset
					if isDriving { onScrub(newOffset) }
				}
			)
			.onScrollPhaseChange { _, phase in
				isDecelerating = phase == .decelerating
				switch phase {
				case .tracking, .interacting: isDriving = true
				case .decelerating: break
				default: isDriving = false
				}
			}
			.background { ticks(offset) }
		}
		.onAppear { position.scrollTo(point: CGPoint(x: target, y: 0)) }
		.onChange(of: target) { _, newTarget in
			guard !isDriving else { return }
			follow(newTarget, animated: !followsInstantly && day != followedDay)
		}
		.onChange(of: isDriving) { _, driving in
			if !driving { follow(target, animated: !followsInstantly && !isDecelerating, force: isDecelerating) }
		}
	}

	/// Scrolls the scale to `newTarget`; one already within half a point of it stays, unless `force`, as a fling that
	/// still moves must be stopped by a scroll even that close, or it drifts on past its day.
	private func follow(_ newTarget: CGFloat, animated: Bool, force: Bool = false) {
		followedDay = day
		guard force || abs(newTarget - offset) > 0.5 else { return }
		if animated, !reduceMotion {
			withAnimation(.snappy(duration: 0.35)) { position.scrollTo(point: CGPoint(x: newTarget, y: 0)) }
		} else {
			position.scrollTo(point: CGPoint(x: newTarget, y: 0))
		}
	}
}

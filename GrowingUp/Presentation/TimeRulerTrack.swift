import Core
import SwiftUI

/// One scale of the time ruler: a horizontal scroll view whose offset is the point of the scale under the fixed needle in
/// the middle, with the ticks drawn for that offset behind it. Inertia and the rubber band at the ends are the system's.
///
/// While the person drags or flings it, the scale drives the day and reports every offset through `onScrub`; otherwise it
/// follows `target`, at once while the other scale drives, animated after a jump. It never echoes its own target back,
/// so the two scales cannot feed each other. A touch takes the day over even while the other scale still flings; a
/// scale that lost it so stops reporting and follows the one touched. A target that moves while its day stays, as when a new eldest person moves
/// the start of the range, is followed at once rather than animated, since nothing moved for the person. A scale let go
/// of while it still flings, as when the ruler stops being active, stops at once on its target.
struct TimeRulerTrack<Ticks: View>: View {
	/// The scale's length in points, from the first day to the last.
	let length: CGFloat
	/// Where the scale should point: the shown day's offset.
	let target: CGFloat
	/// The day `target` stands for.
	let day: CalendarDay
	/// Whether the other scale is being dragged, which this one follows without animation.
	let followsInstantly: Bool
	/// Whether this scale sets the day; see `TimeRulerDriver`.
	@Binding var isDriving: Bool
	/// Where a fling comes to rest from the offset it would stop at.
	let settle: (CGFloat) -> CGFloat
	/// The scale's offset while the person moves it.
	let onScrub: (CGFloat) -> Void
	/// A tap at this offset along the scale, at this height across it.
	let onTap: (_ offset: CGFloat, _ y: CGFloat) -> Void
	/// The ticks for the given offset, filling the scale's frame.
	let ticks: (CGFloat) -> Ticks
	@State private var position: ScrollPosition
	@State private var offset: CGFloat
	/// The day the scale last moved to, which tells a jump from a target that only moved with the range.
	@State private var followedDay: CalendarDay
	/// Whether the scale still moves on its own after a fling.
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
		// The scale opens where it points, before its first frame.
		_position = State(initialValue: ScrollPosition(point: CGPoint(x: target, y: 0)))
		_offset = State(initialValue: target)
		_followedDay = State(initialValue: day)
	}

	var body: some View {
		GeometryReader { geometry in
			let width = geometry.size.width
			ScrollView(.horizontal) {
				// Half the frame of room at both ends, so the needle reaches the first and the last day.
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
				let isTouched = phase == .tracking || phase == .interacting
				if isTouched {
					// A touch takes the day over, even from the other scale while it still flings.
					if !isDriving { isDriving = true }
				} else if phase != .decelerating, isDriving {
					isDriving = false
				}
			}
			.background { ticks(offset) }
		}
		.onAppear { position.scrollTo(point: CGPoint(x: target, y: 0)) }
		.onChange(of: target) { _, newTarget in
			guard !isDriving else { return }
			follow(newTarget, animated: !followsInstantly && day != followedDay)
		}
		// At rest the scale settles on its day; one that lost the day mid-fling, to the other scale or to a ruler no longer
		// active, stops at once and follows it.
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

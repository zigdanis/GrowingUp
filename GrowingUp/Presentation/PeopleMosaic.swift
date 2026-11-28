import Core
import SwiftUI

/// The home screen's grid of people tiles in mosaic order; a tile opens that person full screen, zooming out of it.
///
/// A long press on a tile starts reordering: the tile lifts and follows the finger, its neighbours make room live, and
/// the mosaic scrolls when the finger nears its top or bottom edge. A removed person's tile fades away as its neighbours
/// slide into the gap, under the animation the change comes with. With Reduce Motion, tiles take their new places at once.
///
/// The Home Screen widget hint, while the mosaic offers it, follows the last tile as part of the scrolling content; see
/// `MosaicGridLayout.withWidgetHint`. It is no tile: drags, slots and reordering leave it out.
struct PeopleMosaic: View {
	private static let contentSpace = NamedCoordinateSpace.named("mosaic.content")

	let persons: [Person]
	let pictures: MosaicPicturesPresenter
	/// The person to keep in view: the one the viewer shows, so it closes into a visible tile, or a newly added one.
	let selectedID: UUID?
	/// Gives the mosaic an even number of columns, so no tile straddles the fold of a landscape iPhone Duo.
	let evenColumns: Bool
	/// The narrowest and widest tiles, larger on iPad; see `MosaicGridLayout.tileWidths(idiom:)`.
	let tileWidths: ClosedRange<CGFloat>
	/// Lets few people fill the window, centred in it, as on iPad; see `MosaicGridLayout`.
	let fillsWindow: Bool
	let isReordering: Bool
	/// Whether the widget hint keeps its place after the tiles; reordering hides it but keeps the place, so no tile moves.
	let reservesHint: Bool
	/// The widget hint in its place, while it keeps it; reordering hides it there, so its row or slot keeps its size and
	/// the scroll offset stays put under a lifted tile.
	let hint: ((WidgetHintPlacement) -> WidgetHintStrip)?
	let zoom: Namespace.ID
	let now: () -> Date
	/// The day the tiles show people on; nil for the present.
	let referenceDay: CalendarDay?
	let onOpen: (UUID) -> Void
	let onStartReordering: () -> Void
	let onFinishReordering: () -> Void
	/// Moves a person to an index of the mosaic while reordering.
	let onMove: (UUID, Int) -> Void
	/// Moves a person some places along the mosaic without reordering, for VoiceOver.
	let onShift: (UUID, Int) -> Void
	/// Stores the mosaic's order once a moved tile lands.
	let onSaveOrder: () async -> Void

	@State private var drag: MosaicDrag?
	@State private var autoscroll: MosaicAutoscroll?
	@State private var position = ScrollPosition(idType: UUID.self)
	/// -1 or 1 while a dragged tile is near the top or bottom edge, which scrolls the mosaic that way; otherwise 0.
	@State private var autoscrollDirection = 0
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		GeometryReader { geometry in
			let placed = layout(size: geometry.size)
			let grid = placed.grid
			let placement = placed.hint
			let width = geometry.size.width
			ScrollViewReader { proxy in
				ScrollView {
					VStack(spacing: MosaicGridLayout.spacing) {
						LazyVGrid(
							columns: Array(repeating: GridItem(.fixed(grid.tileWidth), spacing: MosaicGridLayout.spacing), count: grid.columns),
							spacing: MosaicGridLayout.spacing
						) {
							ForEach(persons, id: \.id) { person in
								tile(person, grid: grid, width: width)
									.frame(width: grid.tileWidth, height: grid.tileHeight)
									.transition(.scale(scale: 0.85).combined(with: .opacity))
									.id(person.id)
							}
							if let hint, let placement, placement != .row {
								hidingWhileReordering(hint(placement))
									.frame(width: grid.tileWidth, height: grid.tileHeight)
									.transition(.opacity)
							}
						}
						if let hint, placement == .row {
							hidingWhileReordering(hint(.row))
								.frame(width: grid.contentWidth)
								.transition(.opacity)
						}
					}
					.frame(maxWidth: .infinity)
					.padding(.top, grid.topMargin)
					.padding(.bottom, MosaicGridLayout.spacing)
					// Fills the visible mosaic, so a tap beside or below the tiles finishes reordering.
					.frame(minHeight: geometry.size.height, alignment: .top)
					.contentShape(.rect)
					.simultaneousGesture(finishingTap(grid: grid, width: width), isEnabled: isReordering)
					.overlay(alignment: .topLeading) { floatingTile(grid: grid, width: width) }
					.coordinateSpace(Self.contentSpace)
				}
				.scrollIndicators(.hidden)
				.scrollPosition($position)
				// The finger carries the dragged tile, so it must not scroll the mosaic too; the edges scroll it instead.
				.scrollDisabled(drag != nil)
				.onScrollGeometryChange(
					for: ScrollGeometry.self, of: { $0 },
					action: { old, new in
						autoscroll = MosaicAutoscroll(new)
						// The content slid under a still finger, so the finger now points further along it.
						guard var moved = drag, let location = moved.location else { return }
						moved.location = CGPoint(x: location.x, y: location.y + new.contentOffset.y - old.contentOffset.y)
						drag = moved
						followDrag(grid: grid, width: width)
					}
				)
				.onChange(of: selectedID) { _, id in
					guard let id else { return }
					withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: .center) }
				}
				.task(id: autoscrollDirection) {
					await autoscrollWhileNearAnEdge()
				}
			}
		}
		// The first row's names stay clear of a window's controls.
		.modifier(WindowControlsClearance(edges: .top))
	}

	/// The widget hint, invisible and out of reach while reordering but still taking its room.
	private func hidingWhileReordering(_ strip: WidgetHintStrip) -> some View {
		strip
			.opacity(isReordering ? 0 : 1)
			.allowsHitTesting(!isReordering)
			.accessibilityHidden(isReordering)
	}

	/// The grid in `size` and, while the widget hint keeps its place, where the hint goes.
	private func layout(size: CGSize) -> (grid: MosaicGridLayout, hint: WidgetHintPlacement?) {
		guard reservesHint else {
			let grid = MosaicGridLayout(
				size: size, count: persons.count, evenColumns: evenColumns, minimumTileWidth: tileWidths.lowerBound,
				maximumTileWidth: tileWidths.upperBound, fillsWindow: fillsWindow)
			return (grid, nil)
		}
		let placed = MosaicGridLayout.withWidgetHint(
			size: size, count: persons.count, evenColumns: evenColumns, minimumTileWidth: tileWidths.lowerBound,
			maximumTileWidth: tileWidths.upperBound, fillsWindow: fillsWindow)
		return (placed.grid, placed.hint)
	}

	private func tile(_ person: Person, grid: MosaicGridLayout, width: CGFloat) -> some View {
		let index = persons.firstIndex { $0.id == person.id } ?? 0
		return MosaicTileButton(
			person: person, picture: pictures.picture(for: person)?.image, now: now, referenceDay: referenceDay, isReordering: isReordering,
			isLifted: drag?.id == person.id, zoom: zoom, contentSpace: Self.contentSpace,
			onOpen: { onOpen(person.id) },
			onLift: { lift(person.id) },
			onDrag: { location in
				guard drag?.id == person.id, let index = persons.firstIndex(where: { $0.id == person.id }) else { return }
				drag?.follow(to: location, slotOrigin: grid.origin(ofSlot: index, width: width))
				followDrag(grid: grid, width: width)
			},
			onDrop: { drop(person.id) },
			onStartReordering: onStartReordering,
			onMoveEarlier: index > 0 ? { shift(person.id, by: -1) } : nil,
			onMoveLater: index < persons.count - 1 ? { shift(person.id, by: 1) } : nil)
	}

	/// A tap beside or below the tiles, which finishes reordering.
	///
	/// It recognizes alongside the tiles and measures the tap against their slots, rather than leaving it to hit testing:
	/// a tile's touch area reaches into the gaps around it, by a different amount on each iOS. Reordering finishes once
	/// the touch is handled, so a tile that took the same tap still sees reordering and opens nobody.
	private func finishingTap(grid: MosaicGridLayout, width: CGFloat) -> some Gesture {
		SpatialTapGesture(coordinateSpace: Self.contentSpace).onEnded { tap in
			let tile = grid.slot(ofTileAt: tap.location, count: persons.count, width: width, cornerRadius: MosaicTile.cornerRadius)
			if tile == nil { Task { onFinishReordering() } }
		}
	}

	/// The lifted tile above the mosaic, under the finger, a little larger and higher than its neighbours.
	@ViewBuilder
	private func floatingTile(grid: MosaicGridLayout, width: CGFloat) -> some View {
		if let drag, let index = persons.firstIndex(where: { $0.id == drag.id }) {
			let origin = drag.origin(slotOrigin: grid.origin(ofSlot: index, width: width))
			MosaicTile(person: persons[index], picture: pictures.picture(for: persons[index])?.image, now: now, referenceDay: referenceDay)
				.frame(width: grid.tileWidth, height: grid.tileHeight)
				.scaleEffect(drag.isSettling ? 1 : 1.06)
				.shadow(color: .black.opacity(drag.isSettling ? 0 : 0.3), radius: 24, y: 16)
				.offset(x: origin.x, y: origin.y)
				.allowsHitTesting(false)
				.accessibilityHidden(true)
		}
	}

	// MARK: - Dragging

	private func lift(_ id: UUID) {
		// A tile still gliding into its slot lands at once, so the next one can lift.
		if drag?.isSettling == true { drag = nil }
		guard drag == nil else { return }
		onStartReordering()
		haptics.play(.reorderLifted)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { drag = MosaicDrag(id: id) }
	}

	/// Moves the dragged person to the slot under the floating tile's centre, and scrolls when it nears an edge.
	private func followDrag(grid: MosaicGridLayout, width: CGFloat) {
		guard let drag, !drag.isSettling, drag.location != nil,
			let index = persons.firstIndex(where: { $0.id == drag.id })
		else { return }
		let origin = drag.origin(slotOrigin: grid.origin(ofSlot: index, width: width))
		let centre = CGPoint(x: origin.x + grid.tileWidth / 2, y: origin.y + grid.tileHeight / 2)
		let slot = grid.slot(at: centre, count: persons.count, width: width)
		if slot != index {
			haptics.play(.slotSwapped)
			withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { onMove(drag.id, slot) }
		}
		autoscrollDirection = drag.location.flatMap { autoscroll?.direction(at: $0) } ?? 0
	}

	private func drop(_ id: UUID) {
		guard drag?.id == id, drag?.isSettling == false else { return }
		autoscrollDirection = 0
		haptics.play(.dropped)
		Task { await onSaveOrder() }
		// With Reduce Motion, the tile lands in its slot at once.
		guard !reduceMotion else {
			drag = nil
			return
		}
		withAnimation(.snappy(duration: 0.25)) {
			drag?.isSettling = true
		} completion: {
			if drag?.id == id, drag?.isSettling == true { drag = nil }
		}
	}

	private func shift(_ id: UUID, by offset: Int) {
		haptics.play(.slotSwapped)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { onShift(id, offset) }
		Task { await onSaveOrder() }
	}

	// MARK: - Autoscroll

	/// Scrolls the mosaic a frame at a time while the dragged tile is near an edge, faster the closer the finger is.
	///
	/// It waits a moment first, so a tile dropped near an edge lands where it was dropped.
	private func autoscrollWhileNearAnEdge() async {
		guard autoscrollDirection != 0 else { return }
		try? await Task.sleep(for: MosaicAutoscroll.delay)
		var last = Date()
		while !Task.isCancelled {
			try? await Task.sleep(for: .milliseconds(16))
			let now = Date()
			defer { last = now }
			guard let autoscroll, let location = drag?.location,
				let next = autoscroll.position(after: now.timeIntervalSince(last), location: location)
			else { continue }
			position.scrollTo(y: next)
		}
	}
}

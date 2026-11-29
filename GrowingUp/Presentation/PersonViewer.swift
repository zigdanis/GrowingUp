import Core
import SwiftUI

/// The full-screen cover over the mosaic: the viewer, one person per page, swiping sideways through people in mosaic
/// order, or a new person's empty edit mode, grown out of the "Add" button.
///
/// Swiping down belongs to the zoom transition that closes the viewer back into the shown person's tile. A tap turns
/// the shown page into its in-place edit mode, which locks both swipes until Cancel or Done.
///
/// The time ruler lies over the pager rather than on a page, so swiping between people keeps it as it is: the clock
/// button across from the birthday line, the amber capsule on another day, or the dock with the shown person's photos
/// and birthdays on its scales. Edit mode and a new person hide it.
struct PersonViewer: View {
	let presenter: PeoplePresenter
	/// Whether the time ruler's calendar is open over the viewer.
	@State private var isShowingTimeCalendar = false
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.layoutDirection)
	private var layoutDirection
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		let editMode = presenter.editMode
		GeometryReader { geometry in
			let window = windowSize(of: geometry)
			let layout = PersonPageLayout(window: window)
			if presenter.isAddingPerson {
				// A new person has no page among the people yet: their edit mode lies on the app's glow, which also shrinks
				// back into the button after Cancel.
				AmbientBackground(seeds: [])
					.transition(.opacity)
			} else {
				pager(
					window: window, layout: layout, safeAreaInsets: geometry.safeAreaInsets,
					windowControlsWidth: windowControlsWidth(of: geometry), isEditing: editMode != nil
				)
				.transition(.opacity)
			}
			if let editMode {
				PersonEditModeScene(mode: editMode, layout: layout, window: window, safeAreaInsets: geometry.safeAreaInsets)
					// A session that replaces the open one, such as from a widget link, starts the scene afresh and loads itself.
					.id(ObjectIdentifier(editMode))
					.transition(.opacity)
			} else if !presenter.isAddingPerson {
				timeTravelControls(layout: layout, window: window, trailingInset: geometry.safeAreaInsets.trailing)
					.transition(.opacity)
			}
		}
		.modifier(TimeTravelCalendarOverlay(presenter: presenter, isShown: $isShowingTimeCalendar))
		// Edit mode or a new person, as a widget link opens, takes the screen over the calendar, which belongs to the dock.
		.onChange(of: editMode != nil || presenter.isAddingPerson) { _, isCovered in
			if isCovered { isShowingTimeCalendar = false }
		}
		// So does a widget link to another person while the viewer is already open: their page opens without it.
		.onChange(of: presenter.selectedID) { _, _ in isShowingTimeCalendar = false }
		.background { keyboardCommands }
		.animation(.easeInOut(duration: 0.25), value: editMode != nil)
		.animation(.easeInOut(duration: 0.25), value: presenter.isAddingPerson)
		// The edit mode's name field sits in the top third, clear of the keyboard, so the keyboard never moves the photo;
		// nor does another app's keyboard beside the viewer in Split View.
		.ignoresSafeArea(.keyboard)
		.background(.black)
		// Locks the zoom transition's swipe down while editing. Verified on iOS 18.6 and 27.0 with a drag-down UI test
		// (NavigationTests): with this modifier the cover stays, without it the same drag closes the viewer; after Cancel or
		// Done the swipe zooms back into the tile again. No UIKit hook into the presentation controller is needed. The open
		// dock and its calendar lock it too, so a drag down on the dock folds the dock instead of closing the viewer.
		.interactiveDismissDisabled(editMode != nil || presenter.timeTravelDock == .open || isShowingTimeCalendar)
	}

	private func pager(
		window: CGSize, layout: PersonPageLayout, safeAreaInsets: EdgeInsets, windowControlsWidth: CGFloat, isEditing: Bool
	) -> some View {
		// A paging scroll view rather than a page-style TabView, whose UIKit pager insets its pages by a
		// horizontal safe area (the iPhone Duo's side status bar) and so snaps them off the window.
		ScrollViewReader { proxy in
			ScrollView(.horizontal) {
				LazyHStack(spacing: 0) {
					ForEach(presenter.persons, id: \.id) { person in
						PersonOverviewScene(
							person: person, isSelected: presenter.selectedID == person.id, isEditing: isEditing, configurator: presenter.configurator,
							safeAreaInsets: safeAreaInsets, layout: layout, pageSize: window, windowControlsWidth: windowControlsWidth,
							referenceDay: presenter.referenceClock.day, today: presenter.referenceClock.today,
							calendar: presenter.referenceClock.calendar,
							isDockOpen: presenter.timeTravelDock == .open, isDockClosed: presenter.timeTravelDock == .closed,
							onDismissDock: collapseTimeTravel,
							onEdit: { presenter.edit(person) },
							onClose: presenter.closeViewer,
							onNext: pageAction(from: person, by: 1),
							onPrevious: pageAction(from: person, by: -1)
						)
						.containerRelativeFrame([.horizontal, .vertical])
						.id(person.id)
					}
				}
				.scrollTargetLayout()
			}
			.scrollTargetBehavior(.paging)
			.scrollIndicators(.hidden)
			.scrollPosition(id: page)
			// Edit mode gives every gesture to the photo's framing, so the pager stays on the edited person.
			.scrollDisabled(isEditing)
			.accessibilityHidden(isEditing)
			// On the pager alone: on the whole viewer it would replace the edit mode's own identifiers.
			.accessibilityIdentifier("person.viewer")
			.ignoresSafeArea()
			// A freshly presented pager starts on its first page whatever its position says, so it moves to the tapped person
			// before the zoom reveals it.
			.onAppear { proxy.scrollTo(presenter.selectedID) }
		}
	}

	/// The time ruler at the bottom of the shown page's column: the clock button, the capsule or the dock.
	private func timeTravelControls(layout: PersonPageLayout, window: CGSize, trailingInset: CGFloat) -> some View {
		let clock = presenter.referenceClock
		let person = presenter.persons.first { $0.id == presenter.selectedID }
		return Group {
			switch presenter.timeTravelDock {
			case .closed:
				TimeTravelClockButton(action: openTimeTravel)
					.padding(.trailing, 24)
					.padding(.bottom, 4)
					.frame(maxWidth: .infinity, alignment: .trailing)
			case .compact:
				if let day = clock.day {
					// A launch always starts on the mosaic, whose capsule points the shifted day out; the viewer never repeats it.
					TimeTravelCapsule(
						day: day, today: clock.today, showsRelaunchReminder: false, onOpen: openTimeTravel, onToday: returnToToday,
						onAcknowledgeRelaunch: clock.acknowledgeRelaunch
					)
					.padding(.bottom, 8)
					.frame(maxWidth: .infinity)
				}
			case .open:
				if let range = presenter.referenceRange {
					let active = person?.photo(for: clock.currentDay, today: clock.today, calendar: clock.calendar)
					TimeTravelDock(
						scale: TimeRulerScale(range: range), currentDay: clock.currentDay, today: clock.today,
						birthDay: person?.birthDay(in: clock.calendar),
						marks: TimeRulerMark.marks(
							for: person.map { [$0] } ?? [], in: range, today: clock.today, activePhotoID: active?.id, calendar: clock.calendar),
						isShifted: clock.isShifted, isActive: presenter.timeTravelDock == .open && !isShowingTimeCalendar,
						onSelect: selectRulerDay, onSettle: presenter.settleScrubbedReferenceDay, onToday: returnToToday,
						onPickDate: { isShowingTimeCalendar = true }, onCollapse: collapseTimeTravel
					)
					.padding(.horizontal, 12)
					.padding(.bottom, 8)
					.frame(maxWidth: .infinity)
					.transition(.move(edge: .bottom).combined(with: .opacity))
				}
			}
		}
		.modifier(PageColumn(layout: layout, window: window, trailingInset: trailingInset))
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
		.animation(reduceMotion ? nil : .snappy(duration: 0.3), value: presenter.timeTravelDock)
	}

	/// A day the ruler moved to: a frame of a drag, which only the open dock's ruler moves, or a jump, written at once.
	private func selectRulerDay(_ day: CalendarDay, persist: Bool) {
		if persist {
			presenter.setReferenceDay(day)
		} else {
			presenter.scrubReferenceDay(day)
		}
	}

	private func openTimeTravel() {
		haptics.play(.selectionChanged)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.openTimeTravel() }
	}

	private func collapseTimeTravel() {
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.collapseTimeTravel() }
	}

	private func returnToToday() {
		haptics.play(.saved)
		withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { presenter.returnToToday() }
	}

	/// A hardware keyboard's keys for the shown page: the arrows page through people, Return edits the shown person and
	/// Escape returns to the mosaic. While the time ruler's calendar is open over the page, Escape alone works, and closes
	/// it, so nothing changes beneath the card. Edit mode takes the keys over while it is open.
	@ViewBuilder private var keyboardCommands: some View {
		if isShowingTimeCalendar {
			KeyboardFocusAnchor(commands: KeyboardCommand.calendarOverlay(close: { isShowingTimeCalendar = false }))
				.frame(width: 0, height: 0)
		} else if presenter.editMode == nil, !presenter.isAddingPerson,
			let person = presenter.persons.first(where: { $0.id == presenter.selectedID })
		{
			// The arrows follow the pager, which runs the other way in a right-to-left language.
			let isRightToLeft = layoutDirection == .rightToLeft
			KeyboardFocusAnchor(
				commands: KeyboardCommand.viewer(
					isRightToLeft: isRightToLeft, next: { pageAction(from: person, by: 1)?() },
					previous: { pageAction(from: person, by: -1)?() },
					edit: {
						// As a tap on the page does.
						haptics.play(.editEntered)
						presenter.edit(person)
					},
					close: presenter.closeViewer)
			)
			.frame(width: 0, height: 0)
		}
	}

	/// Pages from `person` to their neighbour `offset` places along, as VoiceOver's "Next person" and "Previous person"
	/// do; nil past either end.
	private func pageAction(from person: Person, by offset: Int) -> (() -> Void)? {
		guard let neighbour = presenter.neighbour(of: person.id, by: offset) else { return nil }
		return {
			withAnimation(reduceMotion ? nil : .default) { presenter.select(neighbour) }
		}
	}

	/// The pager's position as the presenter's selection; the pager reports nil only between pages, which keeps the last one.
	private var page: Binding<UUID?> {
		Binding(
			get: { presenter.selectedID },
			set: { id in
				guard let id else { return }
				presenter.select(id)
			})
	}

	/// How far an iPad window's close, minimize and tile controls reach into its top-leading corner; zero without them,
	/// as full screen. The pages read it here, as the paging scroll view hides the window's corners from their content.
	private func windowControlsWidth(of geometry: GeometryProxy) -> CGFloat {
		guard #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .pad else { return 0 }
		return geometry.containerCornerInsets.topLeading.width
	}

	/// The whole window: the pages draw under the safe areas, so their layout is chosen from the full shape.
	private func windowSize(of geometry: GeometryProxy) -> CGSize {
		let insets = geometry.safeAreaInsets
		return CGSize(
			width: geometry.size.width + insets.leading + insets.trailing, height: geometry.size.height + insets.top + insets.bottom)
	}
}

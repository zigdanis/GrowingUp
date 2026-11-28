import Core
import SwiftUI

/// One person's page in the viewer: their photo edge to edge, the age at the top and the next birthday at the bottom.
///
/// On another day the page shows the person as they were, or will be, then: the photo of that day crossfades in, the age
/// counts whole days without ticking, and a quiet caption says when the photo was taken. Before their birth the page
/// counts down to it over their monogram.
struct PersonOverviewScene: View {
	let person: Person
	let isSelected: Bool
	/// The day the viewer looks at; nil for the present, which ticks every second.
	let referenceDay: CalendarDay?
	let today: CalendarDay
	/// The reference clock's calendar, whose time zone decides the day of a birth or a photo, as on the mosaic.
	let calendar: Calendar
	/// Whether the time ruler's dock is open over the page, which a tap on the page folds instead of editing.
	let isDockOpen: Bool
	/// Whether the time ruler shows only its clock button, which leaves the birthday line its place.
	let isDockClosed: Bool
	let onDismissDock: () -> Void
	/// Whether the viewer's edit mode lies over the pages, which the birthday haptics keep out of.
	let isEditing: Bool
	/// Turns the page into its in-place edit mode; a tap anywhere on the page does it, as there is no visible button.
	let onEdit: () -> Void
	/// Returns to the mosaic, for VoiceOver's escape gesture and actions.
	let onClose: () -> Void
	/// Pages to the next or previous person, for VoiceOver, which reads people without swiping; nil at that end.
	let onNext: (() -> Void)?
	let onPrevious: (() -> Void)?
	let safeAreaInsets: EdgeInsets
	let layout: PersonPageLayout
	/// The whole window, safe areas included, since the page draws edge to edge.
	let pageSize: CGSize
	/// How far a window's controls reach into its top-leading corner, which the age keeps clear of where it sits there.
	let windowControlsWidth: CGFloat
	let now: () -> Date
	@State private var presenter: OverviewPresenter
	@State private var burstStarted: Date?
	/// Whether this page plays the birthday haptics, so only the page that started them stops them.
	@State private var isPlayingCelebration = false
	/// VoiceOver lands on the age of a page the pager arrives at, such as after its "Next person" action.
	@AccessibilityFocusState private var isAgeFocused: Bool
	/// How far the caption keeps above the amber capsule, which grows with the text up to its own largest size.
	@ScaledMetric(relativeTo: .headline)
	private var captionClearance: CGFloat = 72
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@Environment(\.haptics)
	private var haptics
	@Environment(\.scenePhase)
	private var scenePhase

	init(
		person: Person, isSelected: Bool, isEditing: Bool, configurator: SceneConfigurator, safeAreaInsets: EdgeInsets,
		layout: PersonPageLayout, pageSize: CGSize, windowControlsWidth: CGFloat, referenceDay: CalendarDay?, today: CalendarDay,
		calendar: Calendar, isDockOpen: Bool, isDockClosed: Bool, onDismissDock: @escaping () -> Void, onEdit: @escaping () -> Void,
		onClose: @escaping () -> Void, onNext: (() -> Void)?,
		onPrevious: (() -> Void)?
	) {
		self.person = person
		self.isSelected = isSelected
		self.referenceDay = referenceDay
		self.today = today
		self.calendar = calendar
		self.isDockOpen = isDockOpen
		self.isDockClosed = isDockClosed
		self.onDismissDock = onDismissDock
		self.isEditing = isEditing
		self.onEdit = onEdit
		self.onClose = onClose
		self.onNext = onNext
		self.onPrevious = onPrevious
		self.safeAreaInsets = safeAreaInsets
		self.layout = layout
		self.pageSize = pageSize
		self.windowControlsWidth = windowControlsWidth
		now = configurator.now
		_presenter = State(initialValue: OverviewPresenter(loadImage: configurator.loadImage, calendar: calendar))
	}

	var body: some View {
		ZStack {
			PersonPagePhoto(person: person, presenter: presenter, layout: layout, pageSize: pageSize)
			switch layout {
			case .phone:
				pageContent()
			case .widePortrait where layout.spansFold(idiom: UIDevice.current.userInterfaceIdiom):
				// Keeps the age above the middle, where a partly folded iPhone Duo bends.
				pageContent(maxAgeHeight: pageSize.height * 0.42)
					.frame(maxWidth: layout.columnWidth)
					.padding(.leading, safeAreaInsets.leading)
					.padding(.trailing, safeAreaInsets.trailing)
			case .widePortrait:
				// No fold crosses an iPad: the whole photo shows, with the age in a centred column.
				pageContent()
					.frame(maxWidth: layout.columnWidth)
					.frame(maxWidth: .infinity)
					.padding(.leading, safeAreaInsets.leading)
					.padding(.trailing, safeAreaInsets.trailing)
			case .landscape:
				// Everything stays on the trailing half, clear of the fold between the two panes.
				pageContent()
					.frame(maxWidth: layout.columnWidth)
					.padding(.trailing, safeAreaInsets.trailing)
					.frame(width: pageSize.width / 2)
					.frame(maxWidth: .infinity, alignment: .trailing)
			}
			if let burstStarted, isSelected, !reduceMotion {
				BirthdayConfettiView(started: burstStarted, celebration: presenter.celebrationID)
					.accessibilityElement(children: .ignore)
					.accessibilityLabel(Text("Happy birthday!"))
					.accessibilityIdentifier("person.confetti")
					.accessibilityValue(String(presenter.celebrationID))
					.allowsHitTesting(false)
			}
		}
		.ignoresSafeArea(.container)
		// The whole page is the way into edit mode; a tap never competes with the pager's swipes or the zoom's drag down.
		// While the time ruler's dock is open, the first tap only folds it, as a tap beside a menu does.
		.contentShape(Rectangle())
		.onTapGesture {
			if isDockOpen { onDismissDock() } else { edit() }
		}
		.onChange(of: presenter.celebrationID) { _, celebration in
			let started = reduceMotion ? nil : Date()
			burstStarted = started
			// The confetti's own style and start, so every pop and burst is felt as it is seen.
			if let started, isSelected, !isEditing {
				haptics.celebrate(ConfettiStyle(celebration: celebration), startedAt: started)
				isPlayingCelebration = true
			} else {
				stopCelebrating()
			}
		}
		.task(id: burstStarted) {
			guard burstStarted != nil else { return }
			do { try await Task.sleep(for: .seconds(ConfettiStyle.duration)) } catch { return }
			burstStarted = nil
			stopCelebrating()
		}
		.task(id: PersonPictureCandidates.ids(of: person, on: referenceDay, today: today, calendar: calendar)) {
			await presenter.load(person: person, referenceDay: referenceDay, today: today)
		}
		.onChange(of: isSelected) { _, selected in
			if selected { isAgeFocused = true } else { stopCelebrating() }
		}
		.onChange(of: person) { _, changedPerson in
			if !changedPerson.celebratesBirthdays { stopCelebrating() }
			// Neighbouring pages also need fresh age and accessibility text after a saved change.
			tick(changedPerson)
		}
		// Another day celebrates nothing; its age is worked out once per day rather than every second.
		.onChange(of: referenceDay) { _, day in
			if day != nil {
				burstStarted = nil
				stopCelebrating()
			}
			tick(person)
		}
		// Midnight moves today on: another day's anniversary wording, "Turns" or "Turned", follows it.
		.onChange(of: today) { _, _ in tick(person) }
		.onChange(of: isEditing) { _, editing in
			if editing { stopCelebrating() }
		}
		.onChange(of: scenePhase) { _, phase in
			if phase != .active { stopCelebrating() }
		}
		.onDisappear {
			stopCelebrating()
			presenter.tick(person: person, now: now(), referenceDay: referenceDay, today: today, isSelected: false)
		}
		// Restart with every saved change so the ticking loop never reads a stale birthday or celebration choice. Only the
		// shown page in the present ticks every second.
		.task(id: ticksLive ? person : nil) {
			while !Task.isCancelled {
				tick(person)
				guard ticksLive else { break }
				do { try await Task.sleep(for: .seconds(1)) } catch { break }
			}
		}
	}

	private var ticksLive: Bool { isSelected && referenceDay == nil }

	/// Whether the caption shows: never over the open dock, and when it names a photo, only once that photo is on screen,
	/// so a photo that failed to load never gets a date under the monogram. Before birth it names the day of birth.
	private var showsCaption: Bool {
		guard !isDockOpen, !presenter.footerText.isEmpty else { return false }
		return presenter.isUnborn || (presenter.activePhotoID != nil && !presenter.showsMonogram)
	}

	private func tick(_ person: Person) {
		presenter.tick(person: person, now: now(), referenceDay: referenceDay, today: today, isSelected: isSelected)
	}

	/// Turns the page into its edit mode, which the celebration does not carry into.
	private func edit() {
		stopCelebrating()
		haptics.play(.editEntered)
		onEdit()
	}

	private func stopCelebrating() {
		guard isPlayingCelebration else { return }
		isPlayingCelebration = false
		haptics.stopCelebrating()
	}

	/// The age at the top and the birthday card at the bottom, with the middle left to the photo.
	private func pageContent(maxAgeHeight: CGFloat? = nil) -> some View {
		VStack(spacing: 0) {
			ViewThatFits(in: .vertical) {
				ageCard
				ScrollView { ageCard }
					.scrollBounceBehavior(.basedOnSize)
			}
			.frame(maxHeight: maxAgeHeight, alignment: .top)
			// Second after the card: the age takes the height the card leaves, scrolling when it does not fit.
			.layoutPriority(1)
			Spacer(minLength: 24)
			if referenceDay == nil, isDockClosed, person.celebratesBirthdays {
				// At the largest text sizes the countdown wraps and the line grows rather than truncating it. It stops short of
				// the clock button across from it.
				BirthdayLine(birthdayText: presenter.birthdayText, isShown: isSelected)
					.padding(.leading, 24)
					.padding(.trailing, 24 + TimeTravelClockButton.diameter)
					.padding(.bottom, 16)
					// The line gets its full height first, ahead of the age above it.
					.layoutPriority(2)
			} else if referenceDay != nil, showsCaption {
				// Above the amber capsule, which takes the birthday line's place.
				Text(presenter.footerText)
					.font(.subheadline.weight(.medium))
					.foregroundStyle(.white.opacity(0.85))
					.shadow(color: .black.opacity(0.35), radius: 8, y: 2)
					.multilineTextAlignment(.center)
					.frame(maxWidth: .infinity)
					.padding(.horizontal, 24)
					.padding(.bottom, min(captionClearance, 96))
					.accessibilityIdentifier(isSelected ? "person.photoCaption" : "")
			}
		}
		.padding(.top, safeAreaInsets.top + 16)
		.padding(.bottom, safeAreaInsets.bottom)
	}

	/// How much further in the age starts, beside a window's controls: as far as they reach past its column's own inset,
	/// none on the landscape pane, which starts mid-window.
	private var windowControlsClearance: CGFloat {
		guard layout != .landscape else { return 0 }
		let columnInset = layout.columnWidth.map { max(0, (pageSize.width - $0) / 2) } ?? 0
		return max(0, windowControlsWidth + 8 - 24 - columnInset)
	}

	private var ageCard: some View {
		PersonAgeCard(
			name: person.name, primaryValue: presenter.primaryValue, primaryUnit: presenter.primaryUnit,
			secondaryText: presenter.secondaryText, tickerText: presenter.tickerText, accessibilityAge: presenter.accessibilityAge,
			isShown: isSelected, isLarge: layout != .phone && UIDevice.current.userInterfaceIdiom == .pad, isUnborn: presenter.isUnborn,
			isShifted: presenter.isShifted
		)
		// VoiceOver reaches edit mode and the mosaic through the age, the page's main element; activating it edits,
		// like a tap anywhere on the page.
		.accessibilityAction(.default, edit)
		.accessibilityAction(named: Text("Edit"), edit)
		.accessibilityActions {
			if let onNext {
				Button("Next person", action: onNext)
			}
			if let onPrevious {
				Button("Previous person", action: onPrevious)
			}
		}
		.accessibilityAction(named: Text("All people"), onClose)
		.accessibilityAction(.escape, onClose)
		.accessibilityFocused($isAgeFocused)
		.padding(.horizontal, 24)
		.padding(.leading, windowControlsClearance)
	}
}

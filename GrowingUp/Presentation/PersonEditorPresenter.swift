import Core
import Observation
import UIKit

@MainActor
@Observable
final class PersonEditorPresenter {
	let person: Person?
	/// When the session started: the birthday can be no later.
	let maximumBirthday: Date
	/// The time now, which moves on while the session stays open.
	let clock: () -> Date
	let loadImage: (PersonImage) async throws -> UIImage
	/// Decodes a stored original at its full size; see `ImagesCache.loadOriginal(image:)`.
	let loadOriginal: (PersonImage) async throws -> UIImage
	let photoFixtures: [UIImage]?
	let analytics: AnalyticsGateway
	/// The calendar whose time zone decides which day a photo is dated on and which day today is; see `ReferenceClock`.
	let calendar: Calendar
	/// Where newly picked originals wait on disk until the draft is saved or dropped, so a timeline of many new photos
	/// does not hold every one of them in memory; see `StagedOriginalStore`.
	@ObservationIgnored let stagedOriginals = StagedOriginalStore()
	var name: String
	private(set) var birthday: Date
	var isOnWidget: Bool
	var celebratesBirthdays: Bool
	/// Every photo of the person's timeline, the one selected for framing, and which one the widget picture follows. Change
	/// it through the photo methods of `PersonEditorPresenter+Photos`, which keep the widget picture in step.
	var timeline: PhotoTimelineDraft
	/// The selected photo's main picture, with the region of `framingSource` it shows; nil leaves the photo out.
	var appImage: PersonImage? {
		get { timeline.appImage }
		set { timeline.appImage = newValue }
	}
	/// The widget picture, with the region of the primary photo's `framingSource` it shows when that is known.
	var widgetImage: PersonImage?
	/// The selected photo as it was picked; nil for a photo picked before originals were kept, until it is first framed
	/// again.
	var originalImage: PersonImage? {
		get { timeline.originalImage }
		set { timeline.originalImage = newValue }
	}
	/// The alert the edit mode shows; every one also tells `onError`, as no moment after one is a good one to ask for a
	/// rating.
	var error: SceneError? {
		didSet { if error != nil { onError() } }
	}
	private(set) var isBusy = false
	private(set) var isLoading = true
	/// Today as last observed: refreshed at midnight or when the clock or time zone changes while the session stays
	/// open, so whatever shows `photoToday` updates with it; see `refreshToday()`.
	private(set) var observedToday: CalendarDay
	/// Whether the widget picture is the one derived from the primary photo in this session, so a reframed primary photo
	/// can take it along. A widget picture framed separately, or one saved earlier, is never re-derived.
	var widgetPictureIsDerived: Bool { timeline.widgetIsDerived }
	private var birthTimeIsKnown: Bool
	/// Today while a save is in progress, held from its start, so the primary photo, the widget picture framed from it
	/// and the pictures saved as the main ones are those of one day, even when midnight passes before the save lands.
	private(set) var savingToday: CalendarDay?
	/// The persisted fields as they were when `load()` finished; `isDirty` compares against it.
	private var baseline: AddPersonParameters?
	private let addUseCase: AddPersonUseCase
	private let editUseCase: EditPersonUseCase
	private let removeUseCase: RemovePersonUseCase
	private let fetchUseCase: FetchPersonsUseCase
	private let onMutation: (PersonMutation) -> Void
	private let onError: () -> Void

	init(
		person: Person?, addUseCase: AddPersonUseCase, editUseCase: EditPersonUseCase,
		removeUseCase: RemovePersonUseCase, fetchUseCase: FetchPersonsUseCase,
		now: Date = Date(), clock: @escaping () -> Date = Date.init,
		loadImage: @escaping (PersonImage) async throws -> UIImage = ImagesCache.loadImageFromDiskOrMemory,
		loadOriginal: @escaping (PersonImage) async throws -> UIImage = ImagesCache.loadOriginal,
		photoFixtures: [UIImage]? = nil, analytics: AnalyticsGateway = NoopAnalyticsGateway(), calendar: Calendar = .autoupdatingCurrent,
		onError: @escaping () -> Void = {}, onMutation: @escaping (PersonMutation) -> Void
	) {
		self.calendar = calendar
		let birthday = person?.birthday ?? calendar.startOfDay(for: now)
		self.person = person
		maximumBirthday = now
		self.clock = clock
		self.loadImage = loadImage
		self.loadOriginal = loadOriginal
		self.photoFixtures = photoFixtures
		self.analytics = analytics
		name = person?.name ?? ""
		self.birthday = birthday
		birthTimeIsKnown = birthday != calendar.startOfDay(for: birthday)
		isOnWidget = person?.isOnWidget ?? false
		celebratesBirthdays = person?.celebratesBirthdays ?? true
		timeline = PhotoTimelineDraft(person: person, now: now, calendar: calendar)
		observedToday = CalendarDay.today(now: now, calendar: calendar)
		widgetImage = PersonImage(id: person?.widgetPicId, crop: person?.widgetPicCrop)
		self.addUseCase = addUseCase
		self.editUseCase = editUseCase
		self.removeUseCase = removeUseCase
		self.fetchUseCase = fetchUseCase
		self.onMutation = onMutation
		self.onError = onError
	}

	/// Whether the time of birth is known.
	///
	/// `CoreDataPerson.birthdate` is a single date without a "has time" flag, so an unknown time is stored as
	/// local midnight (00:00:00), which the time capsule shows. The time counts as known only when the stored time
	/// of day is not exactly midnight, or once a time is picked; a picked time stores its hour and minute with zero
	/// seconds. A birth time explicitly picked as 00:00 therefore reopens as unknown.
	var hasBirthTime: Bool { birthTimeIsKnown }

	/// The calendar day of birth; setting it keeps the time of birth.
	var dayOfBirth: Date {
		get { birthday }
		set {
			guard birthTimeIsKnown else {
				setBirthday(calendar.startOfDay(for: newValue))
				return
			}
			let time = calendar.dateComponents([.hour, .minute, .second], from: birthday)
			updateBirthday(day: newValue, hour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0)
		}
	}

	/// The time of birth; setting it keeps the day and marks the time as known.
	var timeOfBirth: Date {
		get { birthday }
		set {
			birthTimeIsKnown = true
			let time = calendar.dateComponents([.hour, .minute], from: newValue)
			updateBirthday(day: birthday, hour: time.hour ?? 0, minute: time.minute ?? 0, second: 0)
		}
	}

	/// Whether any persisted field differs from its state when loading finished.
	var isDirty: Bool {
		guard let baseline else { return false }
		return parameters != baseline
	}

	var canSave: Bool { isDirty && isReadyToSave }

	/// Whether a change could be saved now: the name is not blank and nothing is loading or saving.
	var isReadyToSave: Bool {
		!trimmedName.isEmpty && !isBusy && !isLoading
	}

	/// The name as it is saved, without the spaces and line breaks around it; spaces alone are no change to it.
	private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

	/// Image identity decides equality here: every newly picked or reframed picture gets a new identifier. The whole
	/// timeline is saved, with the primary photo's pictures as the main ones; which photo is selected is no change.
	///
	/// Once another photo stands for the person, the `.legacy` photo it took over from is saved as an ordinary undated
	/// one, as the store would save it on this day: a save that reaches the store after midnight then keeps the primary
	/// photo the editor framed the widget picture from, where a `.legacy` photo would count as taken on the new day and
	/// take the main picture back. The draft itself keeps the `.legacy` photo, so a save that fails changes nothing.
	private var parameters: AddPersonParameters {
		let primary = primaryPhoto
		return AddPersonParameters(
			name: trimmedName, dayOfBirth: birthday, timeOfBirth: birthday, appImage: primary?.appImage, widgetImage: widgetImage,
			isOnWidget: isOnWidget, celebratesBirthdays: celebratesBirthdays, originalImage: primary?.originalImage,
			photos: Self.settlingLegacy(timeline.photos, primary: primary))
	}

	/// `photos` with every `.legacy` photo an ordinary undated one, unless it is `primary`; see `PersonPhoto.settlingLegacy`.
	private static func settlingLegacy(_ photos: [PersonPhotoDraft], primary: PersonPhotoDraft?) -> [PersonPhotoDraft] {
		guard let primary, primary.source != .legacy else { return photos }
		return photos.map { draft in
			guard draft.source == .legacy else { return draft }
			var settled = draft
			settled.source = .unspecified
			return settled
		}
	}

	/// Moves the birthday to the time `hour`, `minute` and `second` on the day of `day`, which keeps its era and leap
	/// month, as `calendar` counts them, since only the time of that day is set.
	private func updateBirthday(day: Date, hour: Int, minute: Int, second: Int) {
		guard let date = calendar.date(bySettingHour: hour, minute: minute, second: second, of: day) else { return }
		setBirthday(date)
	}

	/// Moves the birthday to `date`, kept in the past, and brings any age a photo is dated at that the person has not
	/// reached with it down to the age they are today; see `keepPhotoAgesReached()`.
	private func setBirthday(_ date: Date) {
		birthday = clamped(date)
		keepPhotoAgesReached()
	}

	/// Keeps the birthday in the past; an unknown time stays at midnight.
	private func clamped(_ date: Date) -> Date {
		min(date, birthTimeIsKnown ? maximumBirthday : calendar.startOfDay(for: maximumBirthday))
	}

	func load() async {
		guard isLoading else { return }
		defer {
			baseline = parameters
			isLoading = false
		}
		guard person == nil else { return }
		do {
			isOnWidget = try await fetchUseCase.fetchWidgetPersons().count < Constants.widgetPeopleLimit
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			analytics.report(AnalyticsFailure(operation: "load_widget_people", error: error))
		}
	}

	/// Saves the draft; true when the change landed.
	@discardableResult
	func save() async -> Bool {
		guard isDirty, !isBusy, !isLoading else { return false }
		guard !trimmedName.isEmpty else {
			error = SceneError(CoreError.noNameValue)
			return false
		}
		isBusy = true
		savingToday = photoToday
		defer {
			isBusy = false
			savingToday = nil
			// Midnight may have passed while the day was held, making an age brought down reachable again.
			keepPhotoAgesReached()
		}
		// One snapshot of the draft is saved and becomes the baseline: the primary photo's pictures with the widget picture
		// framed from that photo, taken before the wait for the widget's places, so a new time zone meanwhile, which reads
		// the day of birth anew, can't pair one photo's portrait with another's circle.
		let submitted = await snapshotForSave()
		do {
			if isOnWidget {
				let pinned = try await fetchUseCase.fetchWidgetPersons()
				guard pinned.filter({ $0.id != person?.id }).count < Constants.widgetPeopleLimit else {
					throw CoreError.widgetPeopleLimitReached
				}
			}
			let saved: Person
			if let person {
				saved = try await editUseCase.edit(person: person, with: submitted)
			} else {
				saved = try await addUseCase.add(parameters: submitted)
			}
			// The draft now matches what is stored, so the same change cannot be saved twice.
			baseline = submitted
			onMutation(.saved(saved))
			return true
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			// A seventh pinned person, a 21st person after a restore filled the last place, a 25th photo, an age beyond any
			// real one, or photos another edit changed meanwhile, is a rule the alert explains, not a failure.
			let expected: [CoreError] = [.widgetPeopleLimitReached, .peopleLimitReached, .photosLimitReached, .invalidPhotoDate, .personChanged]
			if !expected.contains(where: { $0 == error as? CoreError }) {
				analytics.report(AnalyticsFailure(operation: "save_person", error: error))
			}
		}
		return false
	}

	/// The parameters to save once a stored photo that became primary in this session has given the widget its picture;
	/// derived again should the time zone change which photo is primary while the first picture loaded.
	private func snapshotForSave() async -> AddPersonParameters {
		await deriveWidgetPictureForPrimaryIfNeeded()
		if let primary = primaryPhotoID, primary != timeline.widgetPhotoID { await deriveWidgetPictureForPrimaryIfNeeded() }
		return parameters
	}

	/// Midnight passed, or the clock or time zone changed, while the session stayed open: today moves on, and with it the
	/// latest day a photo can be dated on.
	func refreshToday() {
		observedToday = CalendarDay.today(now: clock(), calendar: calendar)
		// An age a younger birthday brought down may be reachable again.
		keepPhotoAgesReached()
	}

	/// Removes the person; true when the removal landed.
	@discardableResult
	func remove() async -> Bool {
		guard let person, !isBusy else { return false }
		isBusy = true
		defer { isBusy = false }
		do {
			try await removeUseCase.remove(person: person)
			onMutation(.removed(person))
			return true
		} catch is CancellationError {
		} catch {
			self.error = SceneError(error)
			analytics.report(AnalyticsFailure(operation: "remove_person", error: error))
		}
		return false
	}
}

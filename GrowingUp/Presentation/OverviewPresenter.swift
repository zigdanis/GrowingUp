import Core
import Observation
import UIKit

@MainActor
@Observable
final class OverviewPresenter {
	/// The person's photo, chosen by `PersonPictureCandidates` like their mosaic tile; nil while it loads or without one.
	private(set) var image: UIImage?
	private(set) var activePhotoID: UUID?
	/// Whether no photo of the person loads, so the page shows their monogram, as their tile does.
	private(set) var showsMonogram = false
	/// What the page says about the age; nil until the first tick.
	private var text: PersonPageText?
	private(set) var celebrationID = 0
	private var wasCelebrating = false
	/// The person on the chosen day; nil in the present.
	private var shown: PersonOnDay?
	private let loadImage: (PersonImage) async throws -> UIImage
	private let calendar: Calendar
	private let locale: Locale

	init(
		loadImage: @escaping (PersonImage) async throws -> UIImage = ImagesCache.loadImageFromDiskOrMemory, calendar: Calendar = .autoupdatingCurrent,
		locale: Locale = .autoupdatingCurrent
	) {
		self.loadImage = loadImage
		self.calendar = calendar
		self.locale = locale
	}

	var summary: AgeSummary? { text?.summary }
	var secondaryText: String? { text?.secondaryText }
	var tickerText: String { text?.tickerText ?? "" }
	var birthdayText: String { text?.birthdayText ?? "" }
	var accessibilityAge: String { text?.accessibilityAge ?? "" }
	var primaryValue: String { summary?.localizedPrimaryValue(locale: locale) ?? "" }
	var primaryUnit: String { summary?.localizedPrimaryUnit(locale: locale) ?? "" }

	var isUnborn: Bool { shown?.isUnborn ?? false }

	var showsLaterPhoto: Bool {
		shown?.isLater(activePhotoID) ?? false
	}

	/// The age the shown photo was taken at, while it is from later than the shown day.
	var laterPhotoLabel: String? {
		shown?.laterPhotoLabel(activePhotoID, locale: locale)
	}

	var footerText: String {
		guard let shown else { return "" }
		guard !shown.isUnborn else {
			let birth = TimeTravelFormat.date(shown.birthDay, locale: locale, calendar: calendar)
			return String(localized: "Birthday · \(birth)", locale: locale)
		}
		return photoCaption(person: shown.person)
	}

	/// Loads the first of the person's pictures that loads. One that fails gives way to the next, and then to the monogram,
	/// silently like the tile: the monogram is a finished picture, not an error.
	func load(person: Person, referenceDay: CalendarDay? = nil) async {
		let candidates = PersonPictureCandidates.ids(of: person, on: referenceDay, calendar: calendar)
		if image != nil, activePhotoID == candidates.first { return }
		for id in candidates {
			do {
				let loaded = try await loadImage(PersonImage(id: id))
				try Task.checkCancellation()
				image = loaded
				activePhotoID = id
				showsMonogram = false
				return
			} catch is CancellationError {
				return
			} catch {
				continue
			}
		}
		guard !Task.isCancelled else { return }
		image = nil
		activePhotoID = nil
		showsMonogram = true
	}

	func tick(person: Person, now: Date, referenceDay: CalendarDay? = nil, today: CalendarDay = .today(), isSelected: Bool = false) {
		guard let referenceDay else {
			shown = nil
			celebrateIfNeeded(person: person, now: now, isSelected: isSelected)
			text = PersonPageText(person, now: now, calendar: calendar, locale: locale)
			return
		}
		let shown = PersonOnDay(person: person, day: referenceDay, calendar: calendar)
		self.shown = shown
		wasCelebrating = false
		text = PersonPageText(shown, today: today, locale: locale)
	}

	private func celebrateIfNeeded(person: Person, now: Date, isSelected: Bool) {
		let status = BirthdayStatus(birthday: person.birthday, now: now, calendar: calendar)
		// A visible birthday starts a new celebration on every page arrival, at midnight, and when the person's
		// celebrations are turned back on. People who opted out get neither the countdown nor confetti.
		let isCelebrating = isSelected && status.isToday && person.celebratesBirthdays
		if isCelebrating, !wasCelebrating {
			celebrationID += 1
		}
		wasCelebrating = isCelebrating
	}

	/// When the shown photo was taken: its age while it is from later than the shown day, its date otherwise.
	private func photoCaption(person: Person) -> String {
		if let laterPhotoLabel { return String(localized: "Photo · \(laterPhotoLabel)", locale: locale) }
		guard let photo = person.photo(withPicture: activePhotoID),
			let taken = TimeTravelFormat.photoDate(photo.date, locale: locale, calendar: calendar)
		else { return "" }
		return String(localized: "Photo · \(taken)", locale: locale)
	}
}

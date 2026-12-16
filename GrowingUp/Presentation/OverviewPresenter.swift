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
	/// The milestone age shown in large type; minutes are its finest unit, so only `tickerText` changes every second.
	private(set) var summary: AgeSummary?
	/// "and 3 months" under the milestone, or "Turns 6 years old today 🎂" on a birthday; `nil` without a second unit.
	private(set) var secondaryText: String?
	/// The exact remainder, such as "12 days · 04:07:33".
	private(set) var tickerText = ""
	/// The next birthday, such as "Birthday in 14 days"; empty when birthday tracking is disabled.
	private(set) var birthdayText = ""
	/// The age and next birthday as one spoken phrase, such as "5 years and 3 months, Birthday in 12 days".
	private(set) var accessibilityAge = ""
	private(set) var birthdayStatus: BirthdayStatus?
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
				let loaded = try await loadImage(PersonImage(id: id, uiImage: nil))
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
			let status = BirthdayStatus(birthday: person.birthday, now: now, calendar: calendar)
			birthdayStatus = status
			shown = nil
			tickLive(person: person, now: now, status: status, isSelected: isSelected)
			return
		}
		birthdayStatus = nil
		let shown = PersonOnDay(person: person, day: referenceDay, calendar: calendar)
		self.shown = shown
		wasCelebrating = false
		if shown.isUnborn {
			updateBeforeBirth(shown)
		} else {
			updateAge(shown, today: today)
		}
	}

	private func tickLive(person: Person, now: Date, status: BirthdayStatus, isSelected: Bool) {
		// A visible birthday starts a new celebration on every page arrival, at midnight, and when the person's
		// celebrations are turned back on. People who opted out get neither the countdown nor confetti.
		let isCelebrating = isSelected && status.isToday && person.celebratesBirthdays
		if isCelebrating, !wasCelebrating {
			celebrationID += 1
		}
		wasCelebrating = isCelebrating
		updateAge(person: person, now: now)
	}

	/// Derives the milestone age, its ticker and the next-birthday line in the presenter's calendar and locale.
	private func updateAge(person: Person, now: Date) {
		let status = BirthdayStatus(birthday: person.birthday, now: now, calendar: calendar)
		let summary = AgeSummary(birthday: person.birthday, now: now, finestUnit: .minutes, calendar: calendar)
		self.summary = summary
		tickerText = AgeTicker.text(birthday: person.birthday, now: now, summary: summary, calendar: calendar, locale: locale)
		birthdayText = person.celebratesBirthdays ? BirthdayCountdown.text(for: status, locale: locale) : ""
		let age = summary.primary.localizedString(locale: locale)
		// The day someone is born is not a birthday they turn an age on.
		let turning = calendar.component(.year, from: status.date) - calendar.component(.year, from: person.birthday)
		if status.isToday, turning > 0 {
			let years = AgeUnitValue(value: turning, unit: .years).localizedString(locale: locale)
			let turns = String(localized: "Turns \(years) today 🎂", locale: locale)
			secondaryText = turns
			accessibilityAge = "\(age), \(turns)"
		} else {
			let secondary = summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
			secondaryText = secondary
			accessibilityAge = [age, secondary].compactMap { $0 }.joined(separator: " ")
			if person.celebratesBirthdays { accessibilityAge += ", \(birthdayText)" }
		}
	}

	private func updateBeforeBirth(_ shown: PersonOnDay) {
		let summary = shown.summary
		self.summary = summary
		secondaryText = summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
		tickerText = TimeTravelFormat.onDate(shown.day, locale: locale, calendar: calendar)
		birthdayText = ""
		accessibilityAge = "\(String(localized: "born in \(summary.localizedCompact(locale: locale))", locale: locale)), \(tickerText)"
	}

	private func updateAge(_ shown: PersonOnDay, today: CalendarDay) {
		let day = shown.day
		let birth = shown.birthDay
		let birthday = shown.person.birthday
		let end = day.endOfDay(in: calendar)
		let summary = shown.summary
		self.summary = summary
		birthdayText = ""
		let date = TimeTravelFormat.onDate(day, locale: locale, calendar: calendar)
		let years = calendar.dateComponents([.year], from: birthday, to: end).year ?? 0
		let age = AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)
		let phrase: String? =
			if day == birth {
				String(localized: "Day of birth 🎂", locale: locale)
			} else if years == 0 || birth.adding(years: years) != day {
				nil
			} else if day < today {
				String(localized: "Turned \(age) 🎂", locale: locale)
			} else {
				String(localized: "Turns \(age) 🎂", locale: locale)
			}
		if let phrase {
			secondaryText = phrase
			tickerText = date
			accessibilityAge = "\(phrase), \(date)"
		} else {
			secondaryText = summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
			let finestShown = summary.secondary?.unit ?? summary.primary.unit
			let remaining = AgeCalculator.ageComponents(from: birthday, to: end, calendar: calendar).day ?? 0
			let days = finestShown > .days ? AgeUnitValue(value: remaining, unit: .days).localizedString(locale: locale) : nil
			tickerText = [days, date].compactMap { $0 }.joined(separator: " · ")
			let age = [summary.primary.localizedString(locale: locale), secondaryText].compactMap { $0 }.joined(separator: " ")
			accessibilityAge = "\(age), \(date)"
		}
	}

	/// When the shown photo was taken: its age while it is from later than the shown day, its date otherwise.
	private func photoCaption(person: Person) -> String {
		if let laterPhotoLabel { return String(localized: "Photo · \(laterPhotoLabel)", locale: locale) }
		guard let photo = person.photo(withPicture: activePhotoID),
			let taken = TimeTravelFormat.photoDate(
				precision: photo.precision, takenDay: photo.takenDay, ageYears: photo.ageYears, locale: locale, calendar: calendar)
		else { return "" }
		return String(localized: "Photo · \(taken)", locale: locale)
	}
}

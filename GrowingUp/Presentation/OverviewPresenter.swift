import Core
import Observation
import UIKit

@MainActor
@Observable
final class OverviewPresenter {
	/// The person's photo, chosen by `PersonPictureCandidates` like their mosaic tile; nil while it loads or without one.
	private(set) var image: UIImage?
	/// The stored picture `image` shows, which changes together with it; nil without one.
	private(set) var activePhotoID: UUID?
	/// Whether the page looks at a day other than today, where ages count whole days and nothing celebrates.
	private(set) var isShifted = false
	/// Whether the person is not yet born on the day the page looks at; the age then counts down to the day of birth.
	private(set) var isUnborn = false
	/// The quiet caption on another day: when the photo shown was taken, such as "Photo · June 2021", or before birth the
	/// day of birth; empty in the present and for an undated photo. It names the photo on screen, `activePhotoID`, so
	/// while the next day's photo loads it still names the one shown.
	private(set) var footerText = ""
	/// Whether no photo of the person loads, so the page shows their monogram, as their tile does.
	private(set) var showsMonogram = false
	/// The milestone age shown in large type; minutes are its finest unit, so only `tickerText` changes every second.
	private(set) var summary: AgeSummary?
	/// "and 3 months" under the milestone, or "Turns 6 years old today 🎂" on a birthday; `nil` without a second unit.
	private(set) var secondaryText: String?
	/// The exact remainder, such as "12 days · 04:07:33"; on another day the days left and the day, such as
	/// "21 days · on November 5, 2021".
	private(set) var tickerText = ""
	/// The next birthday, such as "Birthday in 14 days"; empty when birthday tracking is disabled.
	private(set) var birthdayText = ""
	/// The age and next birthday as one spoken phrase, such as "5 years and 3 months, Birthday in 12 days".
	private(set) var accessibilityAge = ""
	/// The next birthday in the present; nil on another day, which counts down to none.
	private(set) var birthdayStatus: BirthdayStatus?
	private(set) var celebrationID = 0
	private var wasCelebrating = false
	/// The person whose shown photo the caption names, while the page looks at another day after their birth; nil
	/// otherwise, when the caption names no photo.
	private var captionedPerson: Person?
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

	/// Loads the first of the person's pictures on `referenceDay`, or today for nil, that loads. One that fails gives way
	/// to the next, and then to the monogram, silently like the tile: the monogram is a finished picture, not an error.
	///
	/// The picture shown stays until the next one has loaded, so moving between days crossfades from photo to photo
	/// without a black or monogram frame between them; before the day of birth the monogram shows at once.
	func load(person: Person, referenceDay: CalendarDay? = nil, today: CalendarDay = .today()) async {
		let candidates = PersonPictureCandidates.ids(of: person, on: referenceDay, today: today, calendar: calendar)
		guard !candidates.isEmpty else {
			image = nil
			activePhotoID = nil
			showsMonogram = true
			updatePhotoCaption(person: person)
			return
		}
		if image != nil, activePhotoID == candidates.first { return }
		for id in candidates {
			do {
				let loaded = try await loadImage(PersonImage(id: id, uiImage: nil))
				try Task.checkCancellation()
				image = loaded
				activePhotoID = id
				showsMonogram = false
				updatePhotoCaption(person: person)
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
		updatePhotoCaption(person: person)
	}

	/// Derives the page's age at `now` in the present, or on `referenceDay` when the time ruler moved to another day.
	func tick(person: Person, now: Date, referenceDay: CalendarDay? = nil, today: CalendarDay = .today(), isSelected: Bool = false) {
		guard let referenceDay else {
			let status = BirthdayStatus(birthday: person.birthday, now: now, calendar: calendar)
			birthdayStatus = status
			isShifted = false
			isUnborn = false
			captionedPerson = nil
			footerText = ""
			tickLive(person: person, now: now, status: status, isSelected: isSelected)
			return
		}
		// Another day celebrates nothing and counts down to no birthday; returning to a birthday today starts the confetti
		// afresh.
		birthdayStatus = nil
		isShifted = true
		wasCelebrating = false
		if referenceDay < person.birthDay(in: calendar) {
			updateBeforeBirth(person: person, on: referenceDay)
		} else {
			updateAge(person: person, on: referenceDay, today: today)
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
		// The day someone is born is not a birthday they turn an age on. Whole years up to the end of the birthday, rather
		// than a difference of year numbers, which restart with each era of a calendar such as the Japanese one.
		let birthdayEnd = (calendar.dateInterval(of: .day, for: status.date)?.end ?? status.date).addingTimeInterval(-1)
		let turning = calendar.dateComponents([.year], from: calendar.startOfDay(for: person.birthday), to: birthdayEnd).year ?? 0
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

	// MARK: - Another day

	/// Before the day of birth: the time left until it, counted in whole days, over the day looked at.
	private func updateBeforeBirth(person: Person, on day: CalendarDay) {
		isUnborn = true
		captionedPerson = nil
		let birth = person.birthDay(in: calendar)
		let summary = TimeTravelFormat.span(from: day, to: birth, calendar: calendar)
		self.summary = summary
		secondaryText = summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
		tickerText = TimeTravelFormat.onDate(day, locale: locale, calendar: calendar)
		birthdayText = ""
		footerText = String(localized: "Birthday · \(TimeTravelFormat.date(birth, locale: locale, calendar: calendar))", locale: locale)
		accessibilityAge = "\(String(localized: "born in \(summary.localizedCompact(locale: locale))", locale: locale)), \(tickerText)"
	}

	/// The age on `day`, counted in whole days up to its end, with the days left and the day where the seconds ticked. The
	/// day of birth and its anniversaries say so instead.
	private func updateAge(person: Person, on day: CalendarDay, today: CalendarDay) {
		isUnborn = false
		let birth = person.birthDay(in: calendar)
		let end = day.endOfDay(in: calendar)
		let summary = AgeSummary(birthday: person.birthday, now: end, finestUnit: .days, calendar: calendar)
		self.summary = summary
		birthdayText = ""
		let date = TimeTravelFormat.onDate(day, locale: locale, calendar: calendar)
		// Whole years as the age counts them, on whatever calendar the device shows, so the anniversary is the day it turns.
		let years = calendar.dateComponents([.year], from: person.birthday, to: end).year ?? 0
		captionedPerson = person
		footerText = photoCaption(person: person)
		if day == birth {
			let phrase = String(localized: "Day of birth 🎂", locale: locale)
			secondaryText = phrase
			tickerText = date
			// The phrase says it all; "0 days" before it would only repeat it.
			accessibilityAge = "\(phrase), \(date)"
		} else if years > 0, birth.adding(years: years, calendar: calendar) == day {
			let age = AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)
			let phrase = day < today ? String(localized: "Turned \(age) 🎂", locale: locale) : String(localized: "Turns \(age) 🎂", locale: locale)
			secondaryText = phrase
			tickerText = date
			// The anniversary names the age once, rather than "3 years Turned 3 years old".
			accessibilityAge = "\(phrase), \(date)"
		} else {
			secondaryText = summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
			let finestShown = summary.secondary?.unit ?? summary.primary.unit
			let remaining = AgeCalculator.ageComponents(from: person.birthday, to: end, calendar: calendar).day ?? 0
			let days = finestShown > .days ? AgeUnitValue(value: max(0, remaining), unit: .days).localizedString(locale: locale) : nil
			tickerText = [days, date].compactMap { $0 }.joined(separator: " · ")
			let age = [summary.primary.localizedString(locale: locale), secondaryText].compactMap { $0 }.joined(separator: " ")
			accessibilityAge = "\(age), \(date)"
		}
	}

	/// Names the photo just put on screen, while the caption names one; see `footerText`.
	private func updatePhotoCaption(person: Person) {
		guard captionedPerson != nil else { return }
		captionedPerson = person
		footerText = photoCaption(person: person)
	}

	/// When the photo on screen was taken, such as "Photo · June 2021"; empty for an undated photo, a picture that is no
	/// photo of the timeline, or none.
	private func photoCaption(person: Person) -> String {
		guard let activePhotoID, let photo = person.photos.first(where: { $0.appPicId == activePhotoID }),
			let taken = TimeTravelFormat.photoDate(
				precision: photo.precision, takenDay: photo.takenDay, ageYears: photo.ageYears, locale: locale, calendar: calendar)
		else { return "" }
		return String(localized: "Photo · \(taken)", locale: locale)
	}
}

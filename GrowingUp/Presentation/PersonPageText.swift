import Core
import Foundation

/// What a person's page says about their age, and what VoiceOver says for it.
struct PersonPageText: Equatable {
	/// The milestone age shown in large type; minutes are its finest unit, so only `tickerText` changes every second.
	let summary: AgeSummary
	/// "and 3 months" under the milestone, or "Turns 6 years old today 🎂" on a birthday; `nil` without a second unit.
	let secondaryText: String?
	/// The exact remainder, such as "12 days · 04:07:33"; on a chosen day the date stands in for the seconds.
	let tickerText: String
	/// The next birthday, such as "Birthday in 14 days"; empty when birthday tracking is disabled and on a chosen day.
	let birthdayText: String
	/// The age and next birthday as one spoken phrase, such as "5 years and 3 months, Birthday in 12 days".
	let accessibilityAge: String
}

extension PersonPageText {
	/// The text for the present moment.
	init(_ person: Person, now: Date, calendar: Calendar, locale: Locale) {
		let status = BirthdayStatus(birthday: person.birthday, now: now, calendar: calendar)
		summary = AgeSummary(birthday: person.birthday, now: now, finestUnit: .minutes, calendar: calendar)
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
			secondaryText = Self.andSecondary(summary, locale: locale)
			let spokenAge = [age, secondaryText].compactMap { $0 }.joined(separator: " ")
			accessibilityAge = person.celebratesBirthdays ? "\(spokenAge), \(birthdayText)" : spokenAge
		}
	}

	/// The text for a chosen day, in whole days. `today` tells a birthday that has passed from one still ahead.
	init(_ shown: PersonOnDay, today: CalendarDay, locale: Locale) {
		let calendar = shown.calendar
		let date = TimeTravelFormat.onDate(shown.day, locale: locale, calendar: calendar)
		summary = shown.summary
		birthdayText = ""
		if shown.isUnborn {
			secondaryText = Self.andSecondary(summary, locale: locale)
			tickerText = date
			accessibilityAge = "\(String(localized: "born in \(summary.localizedCompact(locale: locale))", locale: locale)), \(date)"
		} else if let milestone = shown.milestone {
			let phrase = Self.milestoneText(milestone, isPast: shown.day < today, locale: locale)
			secondaryText = phrase
			tickerText = date
			accessibilityAge = "\(phrase), \(date)"
		} else {
			secondaryText = Self.andSecondary(summary, locale: locale)
			let finestShown = summary.secondary?.unit ?? summary.primary.unit
			let end = shown.day.endOfDay(in: calendar)
			let remaining = AgeCalculator.ageComponents(from: shown.person.birthday, to: end, calendar: calendar).day ?? 0
			let days = finestShown > .days ? AgeUnitValue(value: remaining, unit: .days).localizedString(locale: locale) : nil
			tickerText = [days, date].compactMap { $0 }.joined(separator: " · ")
			let age = [summary.primary.localizedString(locale: locale), secondaryText].compactMap { $0 }.joined(separator: " ")
			accessibilityAge = "\(age), \(date)"
		}
	}

	/// The line naming a day of birth or a birthday, which has passed or is still ahead.
	private static func milestoneText(_ milestone: PersonOnDay.Milestone, isPast: Bool, locale: Locale) -> String {
		switch milestone {
		case .dayOfBirth:
			return String(localized: "Day of birth 🎂", locale: locale)
		case .birthday(let years):
			let age = AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)
			return isPast ? String(localized: "Turned \(age) 🎂", locale: locale) : String(localized: "Turns \(age) 🎂", locale: locale)
		}
	}

	/// The finer part of an age, such as "and 3 months".
	private static func andSecondary(_ summary: AgeSummary, locale: Locale) -> String? {
		summary.localizedSecondary(locale: locale).map { String(localized: "and \($0)", locale: locale) }
	}
}

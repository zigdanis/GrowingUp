import Core
import Foundation

enum TimeTravelFormat {
	static func date(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		day.startOfDay(in: calendar).formatted(
			Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
	}

	static func longDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.day().month(.wide).year() }
	}

	static func onDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		String(localized: "on \(longDate(day, locale: locale, calendar: calendar))", locale: locale)
	}

	private static func monthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.wide).year() }
	}

	private static func shortMonthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.abbreviated).year() }
	}

	static func shortMonth(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.abbreviated) }
	}

	static func relative(_ day: CalendarDay, today: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		guard day != today else { return String(localized: "Today", locale: locale) }
		let distance = span(from: min(day, today), to: max(day, today), calendar: calendar).primary.localizedString(locale: locale)
		return day < today ? String(localized: "\(distance) ago", locale: locale) : String(localized: "in \(distance)", locale: locale)
	}

	static func span(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> AgeSummary {
		AgeSummary(birthday: start.startOfDay(in: calendar), now: end.startOfDay(in: calendar), finestUnit: .days, calendar: calendar)
	}

	/// The age reached by the end of `day`, in whole days, so a birthday counts from its start whatever the time of birth.
	static func age(of birthday: Date, on day: CalendarDay, calendar: Calendar) -> AgeSummary {
		AgeSummary(birthday: birthday, now: day.endOfDay(in: calendar), finestUnit: .days, calendar: calendar)
	}

	/// The whole years someone born at `birthday` has completed by the end of `day`.
	static func completedYears(of birthday: Date, on day: CalendarDay, calendar: Calendar) -> Int {
		calendar.dateComponents([.year], from: birthday, to: day.endOfDay(in: calendar)).year ?? 0
	}

	static func photoDate(_ photoDate: PhotoDate, locale: Locale, calendar: Calendar) -> String? {
		let takenDay = photoDate.takenDay
		switch photoDate.precision {
		case .day: return takenDay.map { date($0, locale: locale, calendar: calendar) }
		case .month: return takenDay.map { monthYear($0, locale: locale, calendar: calendar) }
		case .year: return takenDay.map { String($0.year) }
		case .age:
			return photoDate.ageYears.map { years in
				guard years > 0 else { return String(localized: "under a year old", locale: locale) }
				return String(localized: "at \(AgeUnitValue(value: years, unit: .years).localizedString(locale: locale))", locale: locale)
			}
		case .none: return nil
		}
	}

	static func shortPhotoDate(_ photoDate: PhotoDate, locale: Locale, calendar: Calendar) -> String {
		switch (photoDate.precision, photoDate.takenDay, photoDate.ageYears) {
		case (.day, let day?, _), (.month, let day?, _): return shortMonthYear(day, locale: locale, calendar: calendar)
		case (.year, let day?, _): return String(day.year)
		case (.age, _, let years?) where years > 0: return AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)
		case (.age, _, _?): return String(localized: "Under 1", locale: locale)
		default: return "—"
		}
	}

	/// When a photo was taken, written plainly for its mark: the age for an exact day or a given age, such as "18 years" or
	/// "Under 1", and the month or year as known otherwise, since an age from those could be off by up to a year; nil for
	/// an undated photo.
	static func photoAge(_ photo: PersonPhoto, of person: Person, locale: Locale, calendar: Calendar) -> String? {
		switch photo.precision {
		case .none:
			return nil
		case .month, .year, .age:
			return shortPhotoDate(photo.date, locale: locale, calendar: calendar)
		case .day:
			guard let day = photo.takenDay else { return nil }
			return age(of: person.birthday, on: day, calendar: calendar).primary.localizedString(locale: locale)
		}
	}

	private static func format(
		_ day: CalendarDay, locale: Locale, calendar: Calendar, style: (Date.FormatStyle) -> Date.FormatStyle
	) -> String {
		day.startOfDay(in: calendar).formatted(style(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)))
	}
}

import Core
import Foundation

/// The words the time ruler, the pages and the photo timeline use for a day: its date, how far it lies from today and
/// how closely a photo is dated.
enum TimeTravelFormat {
	/// The day in short, such as "Nov 5, 2021" or "5 нояб. 2021 г.".
	static func date(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		day.startOfDay(in: calendar).formatted(
			Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
	}

	/// The day in full, such as "November 5, 2021" or "5 ноября 2021 г.".
	static func longDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		day.startOfDay(in: calendar).formatted(
			Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide).year())
	}

	/// The age's line on another day, such as "on November 5, 2021".
	static func onDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		String(localized: "on \(longDate(day, locale: locale, calendar: calendar))", locale: locale)
	}

	/// The month alone, such as "June 2021" or "июнь 2021 г.".
	static func monthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		day.startOfDay(in: calendar).formatted(
			Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide).year())
	}

	/// The month in short, such as "Jun 2021", for a thumbnail's caption.
	static func shortMonthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		day.startOfDay(in: calendar).formatted(
			Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).year())
	}

	/// How far `day` lies from `today` in its largest unit, such as "5 years ago", "in 2 months" or "Today".
	static func relative(_ day: CalendarDay, today: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		guard day != today else { return String(localized: "Today", locale: locale) }
		let distance = span(from: min(day, today), to: max(day, today), calendar: calendar).primary.localizedString(locale: locale)
		return day < today ? String(localized: "\(distance) ago", locale: locale) : String(localized: "in \(distance)", locale: locale)
	}

	/// The whole days, months and years from `start` to `end`, in the units an age reads in.
	static func span(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> AgeSummary {
		AgeSummary(birthday: start.startOfDay(in: calendar), now: end.startOfDay(in: calendar), finestUnit: .days, calendar: calendar)
	}

	/// When a photo was taken, as closely as it is known: "Jun 3, 2021", "June 2021", "2021" or "at 3 years"; nil for an
	/// undated photo.
	static func photoDate(
		precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?, locale: Locale, calendar: Calendar
	) -> String? {
		switch precision {
		case .day: return takenDay.map { date($0, locale: locale, calendar: calendar) }
		case .month: return takenDay.map { monthYear($0, locale: locale, calendar: calendar) }
		case .year: return takenDay.map { String($0.year) }
		case .age:
			return ageYears.map {
				String(localized: "at \(AgeUnitValue(value: max($0, 0), unit: .years).localizedString(locale: locale))", locale: locale)
			}
		case .none: return nil
		}
	}

	/// A thumbnail's caption: "Jun 2021", "2021", "Age 3" or a dash for an undated photo.
	static func shortPhotoDate(
		precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?, locale: Locale, calendar: Calendar
	) -> String {
		switch (precision, takenDay, ageYears) {
		case (.day, let day?, _), (.month, let day?, _): return shortMonthYear(day, locale: locale, calendar: calendar)
		case (.year, let day?, _): return String(day.year)
		case (.age, _, let years?): return String(localized: "Age \(max(years, 0))", locale: locale)
		default: return "—"
		}
	}
}

import Core
import Foundation

/// The words the time ruler, the pages and the photo timeline use for a day: its date, how far it lies from today and
/// how closely a photo is dated.
///
/// A `CalendarDay` is Gregorian, and so are the ruler's months and years, so dates are always written on the Gregorian
/// calendar in the person's language, whatever calendar the device shows; `calendar` lends only its time zone.
enum TimeTravelFormat {
	/// The day in short, such as "Nov 5, 2021" or "5 нояб. 2021 г.".
	static func date(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		let gregorian = Self.gregorian(like: calendar, locale: locale)
		return day.startOfDay(in: gregorian).formatted(
			Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: gregorian, timeZone: gregorian.timeZone))
	}

	/// The day in full, such as "November 5, 2021" or "5 ноября 2021 г.".
	static func longDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.day().month(.wide).year() }
	}

	/// The age's line on another day, such as "on November 5, 2021".
	static func onDate(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		String(localized: "on \(longDate(day, locale: locale, calendar: calendar))", locale: locale)
	}

	/// The month alone, such as "June 2021" or "июнь 2021 г.".
	static func monthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.wide).year() }
	}

	/// The month in short, such as "Jun 2021", for a thumbnail's caption.
	static func shortMonthYear(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.abbreviated).year() }
	}

	/// The month's short name alone, such as "Jun" or "июн.", for the 1st of a month on the day scale.
	static func shortMonth(_ day: CalendarDay, locale: Locale, calendar: Calendar) -> String {
		format(day, locale: locale, calendar: calendar) { $0.month(.abbreviated) }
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

	/// When a photo was taken, as closely as it is known: "Jun 3, 2021", "June 2021", "2021", "at 3 years" or "under a
	/// year old"; nil for an undated photo.
	static func photoDate(
		precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?, locale: Locale, calendar: Calendar
	) -> String? {
		switch precision {
		case .day: return takenDay.map { date($0, locale: locale, calendar: calendar) }
		case .month: return takenDay.map { monthYear($0, locale: locale, calendar: calendar) }
		case .year: return takenDay.map { String($0.year) }
		case .age:
			return ageYears.map { years in
				guard years > 0 else { return String(localized: "under a year old", locale: locale) }
				return String(localized: "at \(AgeUnitValue(value: years, unit: .years).localizedString(locale: locale))", locale: locale)
			}
		case .none: return nil
		}
	}

	/// A thumbnail's caption: "Jun 2021", "2021", "3 years", "Under 1" or a dash for an undated photo.
	static func shortPhotoDate(
		precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?, locale: Locale, calendar: Calendar
	) -> String {
		switch (precision, takenDay, ageYears) {
		case (.day, let day?, _), (.month, let day?, _): return shortMonthYear(day, locale: locale, calendar: calendar)
		case (.year, let day?, _): return String(day.year)
		case (.age, _, let years?) where years > 0: return AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)
		case (.age, _, _?): return String(localized: "Under 1", locale: locale)
		default: return "—"
		}
	}

	// MARK: - Gregorian

	/// `day` written by `style`, on the Gregorian calendar in `locale`, in the time zone of `calendar`.
	private static func format(
		_ day: CalendarDay, locale: Locale, calendar: Calendar, style: (Date.FormatStyle) -> Date.FormatStyle
	) -> String {
		let gregorian = Self.gregorian(like: calendar, locale: locale)
		return day.startOfDay(in: gregorian).formatted(
			style(Date.FormatStyle(locale: locale, calendar: gregorian, timeZone: gregorian.timeZone)))
	}

	/// The Gregorian calendar in the time zone of `calendar`, for `locale`.
	private static func gregorian(like calendar: Calendar, locale: Locale) -> Calendar {
		var gregorian = Calendar(identifier: .gregorian)
		gregorian.timeZone = calendar.timeZone
		gregorian.locale = locale
		return gregorian
	}
}

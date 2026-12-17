/// When a photo was taken, as exactly as it is known: a day, a month, a year, the person's age then, or nothing. The day
/// and the age stay readable on their own because stored photos may carry a precision without its value.
public struct PhotoDate: Equatable, Sendable {
	public let precision: PhotoDatePrecision
	public let takenDay: CalendarDay?
	public let ageYears: Int?

	init(precision: PhotoDatePrecision, takenDay: CalendarDay? = nil, ageYears: Int? = nil) {
		self.precision = precision
		self.takenDay = takenDay
		self.ageYears = ageYears
	}

	public static let undated = PhotoDate(precision: .none)

	public static func day(_ day: CalendarDay) -> PhotoDate {
		PhotoDate(precision: .day, takenDay: day)
	}

	public static func month(_ month: Int, of year: Int) -> PhotoDate {
		PhotoDate(precision: .month, takenDay: CalendarDay(year: year, month: month, day: 1))
	}

	public static func year(_ year: Int) -> PhotoDate {
		PhotoDate(precision: .year, takenDay: CalendarDay(year: year, month: 1, day: 1))
	}

	public static func age(_ years: Int) -> PhotoDate {
		PhotoDate(precision: .age, ageYears: years)
	}

	public var isDated: Bool { precision != .none }

	public func isDay(_ day: CalendarDay) -> Bool {
		precision == .day && takenDay == day
	}

	public func isMonth(_ month: Int, of year: Int) -> Bool {
		precision == .month && takenDay?.year == year && takenDay?.month == month
	}

	public func isYear(_ year: Int) -> Bool {
		precision == .year && takenDay?.year == year
	}

	/// The day the photo counts from: the start of its period, or the birthday when the period holds it; nil when
	/// undated or when the precision lacks its value.
	public func anchorDay(birthday: CalendarDay) -> CalendarDay? {
		switch precision {
		case .day:
			return takenDay
		case .month:
			return takenDay.map { taken in
				taken.year == birthday.year && taken.month == birthday.month ? birthday : CalendarDay(year: taken.year, month: taken.month, day: 1)
			}
		case .year:
			return takenDay.map { taken in taken.year == birthday.year ? birthday : CalendarDay(year: taken.year, month: 1, day: 1) }
		case .age:
			return ageYears.map { birthday.adding(years: $0) }
		case .none:
			return nil
		}
	}
}

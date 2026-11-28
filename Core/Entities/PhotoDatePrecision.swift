/// How closely a person's photo is dated, which decides the day it takes its place on their timeline from.
public enum PhotoDatePrecision: String, Codable, Hashable, Sendable, CaseIterable {
	/// Taken on a known day.
	case day
	/// Taken in a known month; it shows from the month's first day.
	case month
	/// Taken in a known year; it shows from January 1.
	case year
	/// Taken at a known age in whole years; it shows from that birthday, and moves with the birthday.
	case age
	/// Not dated: it stands in only where no dated photo can.
	case none
}

import Foundation

/// A birthday as it is edited: a day, and a time of day once it is known, never later than `latest`.
///
/// `CoreDataPerson.birthdate` is a single date without a "has time" flag, so an unknown time is stored as local midnight
/// (00:00:00), which the time capsule shows. The time counts as known only when the stored time of day is not exactly
/// midnight, or once a time is picked; a picked time stores its hour and minute with zero seconds. A birth time explicitly
/// picked as 00:00 therefore reopens as unknown.
struct BirthDate: Equatable {
	/// The birthday as it is saved.
	private(set) var date: Date
	/// Whether the time of birth is known.
	private(set) var hasTime: Bool
	/// The latest birthday allowed: the moment the editing started.
	let latest: Date
	let calendar: Calendar

	init(_ date: Date, latest: Date, calendar: Calendar) {
		self.date = date
		hasTime = Self.hasTime(date, calendar: calendar)
		self.latest = latest
		self.calendar = calendar
	}

	/// Whether a stored birthday has a known time of birth: anything but local midnight.
	static func hasTime(_ date: Date, calendar: Calendar) -> Bool {
		date != calendar.startOfDay(for: date)
	}

	/// Moves the birthday to the calendar day of `day`, keeping the time of birth.
	mutating func setDay(_ day: Date) {
		guard hasTime else {
			date = clamped(calendar.startOfDay(for: day))
			return
		}
		let time = calendar.dateComponents([.hour, .minute, .second], from: date)
		update(day: day, hour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0)
	}

	/// Sets the time of birth to the hour and minute of `time`, keeping the day, and marks the time as known.
	mutating func setTime(_ time: Date) {
		hasTime = true
		let components = calendar.dateComponents([.hour, .minute], from: time)
		update(day: date, hour: components.hour ?? 0, minute: components.minute ?? 0, second: 0)
	}

	private mutating func update(day: Date, hour: Int, minute: Int, second: Int) {
		guard let combined = calendar.date(bySettingHour: hour, minute: minute, second: second, of: day) else { return }
		date = clamped(combined)
	}

	/// Keeps the birthday in the past; an unknown time stays at midnight.
	private func clamped(_ date: Date) -> Date {
		min(date, hasTime ? latest : calendar.startOfDay(for: latest))
	}
}

import Core

/// What the mosaic's pictures are loaded for: the people, as they look on the day the mosaic shows, nil for today, and
/// today itself, which midnight moves on, in the calendar and time zone that read the photos' days; see
/// `ReferenceClock.calendarIdentity`. A change to any of them loads them again: a new time zone can move a photo dated by
/// age to another day while today stays the same.
struct MosaicPicturesRequest: Equatable {
	let persons: [Person]
	let referenceDay: CalendarDay?
	let today: CalendarDay
	let calendarIdentity: String
}

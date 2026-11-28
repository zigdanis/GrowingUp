import Core

/// What the mosaic's pictures are loaded for: the people, as they look on the day the mosaic shows, nil for today, and
/// today itself, which midnight moves on. A change to any of them loads them again.
struct MosaicPicturesRequest: Equatable {
	let persons: [Person]
	let referenceDay: CalendarDay?
	let today: CalendarDay
}

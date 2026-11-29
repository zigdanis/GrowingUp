import Core

/// What the mosaic's pictures are loaded for: the people, as they look on the day the mosaic shows, nil for today.
struct MosaicPicturesRequest: Equatable {
	let persons: [Person]
	let referenceDay: CalendarDay?
}

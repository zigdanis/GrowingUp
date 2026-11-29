import Core

struct MosaicPicturesRequest: Equatable {
	let persons: [Person]
	let referenceDay: CalendarDay?
}

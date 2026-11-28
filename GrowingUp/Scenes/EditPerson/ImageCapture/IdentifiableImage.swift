import Core
import UIKit

struct IdentifiableImage: Identifiable {
	let id = UUID()
	let image: UIImage
	/// The day the photo was taken, when known, and what says so; see `PickedPhoto`.
	let takenDay: CalendarDay?
	let dateSource: PhotoDateSource

	init(image: UIImage, takenDay: CalendarDay? = nil, dateSource: PhotoDateSource = .unspecified) {
		self.image = image
		self.takenDay = takenDay
		self.dateSource = dateSource
	}
}

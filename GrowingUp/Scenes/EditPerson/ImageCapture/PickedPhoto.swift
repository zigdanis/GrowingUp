import UIKit

/// A photo picked or taken for a person, with when it was taken, when anything records it.
struct PickedPhoto {
	let image: UIImage
	let takenDate: Date?

	init(image: UIImage, takenDate: Date? = nil) {
		self.image = image
		self.takenDate = takenDate
	}
}

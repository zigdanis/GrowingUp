import UIKit

struct IdentifiableImage: Identifiable {
	let id = UUID()
	let image: UIImage
	/// When the photo was taken, when known; see `PickedPhoto`.
	let takenDate: Date?

	init(image: UIImage, takenDate: Date? = nil) {
		self.image = image
		self.takenDate = takenDate
	}
}

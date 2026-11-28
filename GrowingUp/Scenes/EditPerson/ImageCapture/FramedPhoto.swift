import Core
import UIKit

/// A picture framed from a photo: the photo, the region of it the picture shows, and the picture rendered from that
/// region at its slot's stored size. The photo stays whole, so the picture can be framed again from all of it.
struct FramedPhoto {
	let source: UIImage
	let crop: PhotoCrop
	let picture: UIImage
	/// When the photo was taken, as its metadata or the camera records it; nil when unknown, as for a stored photo.
	let takenDate: Date?

	init(source: UIImage, crop: PhotoCrop, picture: UIImage, takenDate: Date? = nil) {
		self.source = source
		self.crop = crop
		self.picture = picture
		self.takenDate = takenDate
	}

	/// The same framing of a photo taken at `takenDate`.
	func taken(at takenDate: Date?) -> FramedPhoto {
		FramedPhoto(source: source, crop: crop, picture: picture, takenDate: takenDate)
	}
}

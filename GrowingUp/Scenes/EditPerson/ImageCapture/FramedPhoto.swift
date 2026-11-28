import Core
import UIKit

/// A picture framed from a photo: the photo, the region of it the picture shows, and the picture rendered from that
/// region at its slot's stored size. The photo stays whole, so the picture can be framed again from all of it.
struct FramedPhoto {
	let source: UIImage
	let crop: PhotoCrop
	let picture: UIImage
	/// The day the photo was taken, as its metadata or the camera records it; nil when unknown, as for a stored photo.
	let takenDay: CalendarDay?
	/// What says the photo was taken on `takenDay`; see `PickedPhoto.dateSource`.
	let dateSource: PhotoDateSource

	init(source: UIImage, crop: PhotoCrop, picture: UIImage, takenDay: CalendarDay? = nil, dateSource: PhotoDateSource = .unspecified) {
		self.source = source
		self.crop = crop
		self.picture = picture
		self.takenDay = takenDay
		self.dateSource = takenDay == nil ? .unspecified : dateSource
	}

	/// The same framing of a photo taken on `takenDay`, as `dateSource` says.
	func taken(on takenDay: CalendarDay?, source dateSource: PhotoDateSource) -> FramedPhoto {
		FramedPhoto(source: source, crop: crop, picture: picture, takenDay: takenDay, dateSource: dateSource)
	}
}

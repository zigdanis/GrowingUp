import Core
import UIKit

/// A picture framed from a photo: the photo, the region of it the picture shows, and the picture rendered from that
/// region at its slot's stored size. The photo stays whole, so the picture can be framed again from all of it.
struct FramedPhoto {
	let source: UIImage
	let crop: PhotoCrop
	let picture: UIImage
	/// The day the photo was taken, as its metadata or the camera records it; nil when unknown, as for a stored photo.
	var takenDay: CalendarDay?
	/// What says the photo was taken on `takenDay`; see `PickedPhoto.dateSource`.
	var dateSource: PhotoDateSource = .unspecified
}

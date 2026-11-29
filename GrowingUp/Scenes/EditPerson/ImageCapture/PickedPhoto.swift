import Core
import UIKit

/// A photo picked or taken for a person, with the day it was taken, when anything records it, and what says so.
struct PickedPhoto: Identifiable {
	let id = UUID()
	let image: UIImage
	/// The day on the clock where the photo was taken; nil when unknown.
	var takenDay: CalendarDay?
	/// `.exif` for a day the photo's own metadata or library records, `.manual` for a photo just taken with the camera.
	var dateSource: PhotoDateSource = .unspecified
}

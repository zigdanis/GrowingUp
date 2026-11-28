import Core
import UIKit

/// A photo picked or taken for a person, with the day it was taken, when anything records it, and what says so.
struct PickedPhoto {
	let image: UIImage
	/// The day on the clock where the photo was taken; nil when unknown.
	let takenDay: CalendarDay?
	/// `.exif` for a day the photo's own metadata or library records, `.manual` for a photo just taken with the camera.
	let dateSource: PhotoDateSource

	init(image: UIImage, takenDay: CalendarDay? = nil, dateSource: PhotoDateSource = .unspecified) {
		self.image = image
		self.takenDay = takenDay
		self.dateSource = takenDay == nil ? .unspecified : dateSource
	}
}

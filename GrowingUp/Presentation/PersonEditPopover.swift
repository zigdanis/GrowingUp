import Foundation

/// The centred card the in-place edit mode shows over a dim layer, one at a time.
enum PersonEditPopover: Equatable {
	/// The calendar for the day of birth.
	case date
	/// The hour and minute wheels for the time of birth.
	case time
	/// When the photo with this identity was taken: a day, a month, a year or an age.
	case photoDate(UUID)

	/// Whether it is a photo's date card, which always shows centred, having no capsule to pop over.
	var isPhotoDate: Bool {
		if case .photoDate = self { return true }
		return false
	}
}

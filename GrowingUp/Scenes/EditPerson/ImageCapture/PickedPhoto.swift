import Core
import UIKit

struct PickedPhoto: Identifiable {
	let id = UUID()
	let image: UIImage
	var takenDay: CalendarDay?
	var dateSource: PhotoDateSource = .unspecified
}

import Core
import UIKit

struct WidgetCropRequest: Identifiable {
	let id = UUID()
	let primaryPhotoID: UUID
	let image: UIImage
	let initialCrop: PhotoCrop?
}

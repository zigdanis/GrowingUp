import Core
import UIKit

/// The widget's circle about to be framed: the primary photo it is framed from, that photo's framing source and the
/// region the crop opens on. A circle framed from a photo that stopped being primary meanwhile is dropped.
struct WidgetCropRequest: Identifiable {
	let id = UUID()
	let primaryPhotoID: UUID
	let image: UIImage
	let initialCrop: PhotoCrop?
}

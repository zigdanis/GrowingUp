import Core
import UIKit

/// The widget picture being edited and the photo it was framed from. It stands for the person only while that photo is
/// the primary one; under any other primary photo the widget shows that photo's own portrait.
struct WidgetPictureDraft {
	/// The picture as it was stored or framed, whichever photo is primary now.
	private(set) var image: PersonImage?
	/// The photo `image` was framed from; nil when it belongs to none, so the primary photo's portrait replaces it.
	private var photoID: UUID?

	init(person: Person?) {
		image = PersonImage(id: person?.widgetPicId, crop: person?.widgetPicCrop)
		photoID = person?.photo(on: nil)?.id
	}

	/// The picture the widget gets while `primary` is the person's primary photo.
	func picture(primary: PersonPhotoDraft?) -> PersonImage? {
		guard let primary else { return photoID == nil ? image : nil }
		guard primary.id != photoID else { return image }
		return PersonImage(id: primary.appImage.id, uiImage: primary.appImage.uiImage)
	}

	/// The region of `primary`'s original, `photoSize` pixels large, that framing the widget picture starts from: its
	/// own when it was framed from that photo, else the centred square of the portrait.
	func cropStart(primary: PersonPhotoDraft, photoSize: CGSize) -> PhotoCrop {
		if photoID == primary.id, let crop = image?.crop { return crop }
		let main = primary.originalImage == nil ? PhotoCrop.whole : primary.appImage.crop ?? .whole
		return WidgetPictureDeriver.crop(centredIn: main, ofPhotoSized: photoSize)
	}

	mutating func frame(_ framed: FramedPhoto, from photoID: UUID?) {
		image = PersonImage(uiImage: framed.picture, crop: framed.crop)
		self.photoID = photoID
	}

	/// Call before `photo` gets a new portrait: a widget picture that is just its portrait follows the new framing.
	mutating func portraitWillChange(of photo: PersonPhotoDraft) {
		if image?.id == photo.appImage.id { photoID = nil }
	}

	mutating func clear() {
		image = nil
		photoID = nil
	}
}

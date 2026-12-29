import Core
import Foundation

extension PersonPhotoDraft {
	/// A newly picked photo: its main picture as framed, the whole photo as its original, and the day the pick brought,
	/// recorded by the file or given by hand.
	init(_ framed: FramedPhoto, addedAt: Date) {
		self.init(
			id: UUID(), appImage: PersonImage(uiImage: framed.picture, crop: framed.crop), originalImage: PersonImage(uiImage: framed.source),
			exifDay: framed.dateSource == .exif ? framed.takenDay : nil, addedAt: addedAt)
		date = framed.takenDay.map(PhotoDate.day) ?? .undated
	}

	/// Gives the photo a newly framed main picture. A photo without an original keeps the picture it had as one.
	mutating func reframe(_ framed: FramedPhoto) {
		keepAppImageAsOriginal()
		appImage = PersonImage(uiImage: framed.picture, crop: framed.crop)
	}
}

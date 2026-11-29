import Foundation

/// How a photo is marked while the time ruler shows a day before the photo was taken: the person had not grown into
/// it yet. No style changes the photo itself; each adds one small, warm mark and says which age the photo is from.
enum LaterPhotoStyle: String, CaseIterable, Identifiable {
	/// The `UserDefaults` key of the style Settings picks while the three are compared on devices.
	static let storageKey = "laterPhotoStyle"
	/// An amber seal on the photo: a seedling and the age the photo was taken at.
	case seal
	/// The seal on the corner of a thin butter sheet round the tile.
	case sealedSheet
	/// A sticker on a butter sheet with one corner lifted; the seedling and the age are printed on its underside.
	case sticker

	var id: Self { self }

	var title: LocalizedStringResource {
		switch self {
		case .seal: "Seal"
		case .sealedSheet: "Seal and frame"
		case .sticker: "Sticker"
		}
	}
}

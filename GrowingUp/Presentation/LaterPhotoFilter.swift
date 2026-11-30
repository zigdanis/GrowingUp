import SwiftUI

/// How a photo looks while the day shown is before the day it was taken: the filter the person chose.
/// Each case has its own modifier; `LaterPhotoFiltered` picks it. The shaders are in `LaterPhoto.metal`.
enum LaterPhotoFilter: String, CaseIterable, Identifiable {
	/// The `UserDefaults` key of the filter Settings picks while the filters are compared on devices.
	static let storageKey = "laterPhotoFilter"
	/// A risograph print: coral, blue and yellow halftone on cream paper with a navy key line. `LaterPhotoRiso`.
	case riso
	/// The same inks as flat spot colour, without dots. `LaterPhotoInkSplit`.
	case inkSplit
	/// False-colour film: everything moves towards rose, pink and violet. `LaterPhotoAerochrome`.
	case aerochrome

	var id: Self { self }

	var title: LocalizedStringResource {
		switch self {
		case .riso: "Risograph"
		case .inkSplit: "Poster inks"
		case .aerochrome: "Aerochrome"
		}
	}
}

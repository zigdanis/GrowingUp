import SwiftUI

/// The paper the sheet styles are made of.
enum LaterPhotoPaper {
	/// The sticker's own backing, seen where a corner lifts and on its label.
	static let underside = Color.white
	/// The ink printed on the underside.
	static let ink = Color(red: 0.16, green: 0.13, blue: 0.10)

	/// Warm butter, never grey or white. On a dark screen it goes deeper, not paler, so a sheet round a tile does not
	/// outshine the photo or the seal on it.
	static func butter(for scheme: ColorScheme) -> Color {
		scheme == .dark ? Color(red: 0.80, green: 0.66, blue: 0.40) : Color(red: 1.0, green: 0.957, blue: 0.851)
	}
}

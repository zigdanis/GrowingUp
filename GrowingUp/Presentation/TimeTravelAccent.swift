import SwiftUI

/// The time ruler's two signal colours, the same in every theme so they read at a glance: amber means "not today" and
/// nothing else in the app, cyan marks today and the way back to it.
enum TimeTravelAccent {
	/// The capsule's fill and the needle on another day.
	static let amber = Color(red: 1.0, green: 0.773, blue: 0.239)
	/// Amber text and glyphs on a dark background, such as the age's line on a photo.
	static let amberInkOnDark = Color(red: 1.0, green: 0.82, blue: 0.36)
	/// Amber text on a light background, such as the dock over the light mosaic.
	static let amberInkOnLight = Color(red: 0.478, green: 0.310, blue: 0.0)
	/// Text and glyphs on an amber fill.
	static let onAmber = Color(red: 0.102, green: 0.071, blue: 0.0)
	/// Today: the needle in the present, today's mark, the "Today" buttons and days of birth.
	static let cyan = Color(red: 0.353, green: 0.851, blue: 0.957)
	/// Cyan marks on a light background.
	static let cyanInkOnLight = Color(red: 0.0, green: 0.42, blue: 0.53)
	/// Text and glyphs on a cyan fill.
	static let onCyan = Color(red: 0.0, green: 0.118, blue: 0.161)

	/// Amber text readable on `scheme`.
	static func amberInk(for scheme: ColorScheme) -> Color {
		scheme == .dark ? amberInkOnDark : amberInkOnLight
	}

	/// Cyan marks readable on `scheme`.
	static func cyanInk(for scheme: ColorScheme) -> Color {
		scheme == .dark ? cyan : cyanInkOnLight
	}
}

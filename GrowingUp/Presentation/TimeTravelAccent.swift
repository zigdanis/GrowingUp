import SwiftUI

enum TimeTravelAccent {
	static let amber = Color(red: 1.0, green: 0.773, blue: 0.239)
	static let amberInkOnDark = Color(red: 1.0, green: 0.82, blue: 0.36)
	static let amberInkOnLight = Color(red: 0.478, green: 0.310, blue: 0.0)
	static let onAmber = Color(red: 0.102, green: 0.071, blue: 0.0)
	static let cyan = Color(red: 0.353, green: 0.851, blue: 0.957)
	static let cyanInkOnLight = Color(red: 0.0, green: 0.42, blue: 0.53)
	static let onCyan = Color(red: 0.0, green: 0.118, blue: 0.161)

	static func amberInk(for scheme: ColorScheme) -> Color {
		scheme == .dark ? amberInkOnDark : amberInkOnLight
	}

	static func cyanInk(for scheme: ColorScheme) -> Color {
		scheme == .dark ? cyan : cyanInkOnLight
	}
}

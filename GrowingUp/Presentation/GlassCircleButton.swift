import SwiftUI

/// A quiet round glass button: the time ruler's clock in the present, and "Add" beside the amber capsule.
struct GlassCircleButton: View {
	static let diameter: CGFloat = 50

	let systemImage: String
	let title: LocalizedStringKey
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Image(systemName: systemImage)
				.font(.title3.weight(.semibold))
				.frame(width: Self.diameter, height: Self.diameter)
				.background { TimeTravelGlass(shape: Circle()) }
				.contentShape(Circle())
		}
		.buttonStyle(.plain)
		.foregroundStyle(.primary)
		.accessibilityLabel(Text(title))
		.accessibilityShowsLargeContentViewer {
			Image(systemName: systemImage)
			Text(title)
		}
	}

	/// The one trace of the time ruler in the present, at the bottom trailing corner, beside "Add" on the mosaic and across
	/// from the birthday line on a person's page, that raises the dock.
	static func clock(action: @escaping () -> Void) -> some View {
		GlassCircleButton(systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", title: "Show another date", action: action)
			.dynamicTypeSize(...DynamicTypeSize.accessibility1)
			.accessibilityIdentifier("timeTravel.open")
	}
}

import SwiftUI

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
				.background { MosaicGlass(shape: Circle(), castsShadow: true) }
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

	static func clock(action: @escaping () -> Void) -> some View {
		GlassCircleButton(systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", title: "Show another date", action: action)
			.dynamicTypeSize(...DynamicTypeSize.accessibility1)
			.accessibilityIdentifier("timeTravel.open")
	}
}

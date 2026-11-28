import SwiftUI

/// The one trace of the time ruler in the present: a quiet round glass button at the bottom trailing corner, beside "Add"
/// on the mosaic and across from the birthday line on a person's page, that raises the dock.
struct TimeTravelClockButton: View {
	static let diameter: CGFloat = 50

	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
				.font(.title3.weight(.semibold))
				.frame(width: Self.diameter, height: Self.diameter)
				.background { TimeTravelGlass(shape: Circle()) }
				.contentShape(Circle())
		}
		.buttonStyle(.plain)
		.foregroundStyle(.primary)
		.dynamicTypeSize(...DynamicTypeSize.accessibility1)
		.accessibilityLabel(Text("Show another date"))
		.accessibilityShowsLargeContentViewer {
			Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
			Text("Show another date")
		}
		.accessibilityIdentifier("timeTravel.open")
	}
}

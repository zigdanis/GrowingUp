import SwiftUI

/// Shown when nobody is pinned to the widget: asks to choose who to show when the library has people, and to add someone
/// when it is empty. The small widget drops the caption. Either way the tap opens the same link, and the app decides
/// whether it shows the people to choose from or a new person.
struct EmptyWidgetView: View {
	let isCompact: Bool
	let libraryHasPeople: Bool

	var body: some View {
		VStack(spacing: isCompact ? 6 : 10) {
			Image(systemName: libraryHasPeople ? "checklist" : "plus")
				.font(.system(size: isCompact ? 16 : 20, weight: .semibold))
				.frame(width: isCompact ? 40 : 52, height: isCompact ? 40 : 52)
				.background { Circle().fill(.primary.opacity(0.1)) }
			Text(libraryHasPeople ? "Choose who to show" : "Add someone", tableName: "Widget")
				.font(.system(size: isCompact ? 15 : 17, weight: .semibold))
			if !isCompact {
				Text("Choose people in GrowingUp", tableName: "Widget")
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		}
		.multilineTextAlignment(.center)
		.lineLimit(2)
		.minimumScaleFactor(0.7)
		.padding(16)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.widgetURL(URL(string: "growingup-app://add-person"))
	}
}

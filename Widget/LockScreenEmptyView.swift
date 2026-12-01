import Core
import SwiftUI

/// Shown when nobody is pinned.
struct LockScreenEmptyView: View {
	let libraryHasPeople: Bool

	var body: some View {
		Label {
			Text(libraryHasPeople ? "Choose who to show" : "Add someone", tableName: "Widget")
		} icon: {
			Image(systemName: libraryHasPeople ? "checklist" : "person.crop.circle.badge.plus")
		}
		.font(.headline)
		.frame(maxWidth: .infinity, alignment: .leading)
		.widgetURL(URL(string: "growingup-app://\(Constants.widgetAddPersonHost)"))
	}
}

import Core
import SwiftUI

/// Shown when nobody is pinned: asks to choose who to show when the library has people, and to add someone when it is
/// empty; the tap opens the app, which shows the people to choose from or a new person.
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

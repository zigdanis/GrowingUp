import Core
import SwiftUI

/// The Lock Screen widget, so the app's UI-test harness can render it outside WidgetKit.
struct LockScreenWidgetContentView: View {
	let entry: LockScreenEntry
	@Environment(\.locale)
	private var locale

	var body: some View {
		switch entry.content {
		case .loaded(let person):
			// Accessory widgets cannot hold links, so the whole widget opens the person.
			RectangularAgeView(text: LockScreenText(name: person.name, birthday: person.birthday, now: entry.date, locale: locale))
				.privacySensitive()
				.widgetURL(person.deepLinkURL)
		case .nobodyPinned(let libraryHasPeople):
			message(
				libraryHasPeople ? "Choose who to show" : "Add someone",
				systemImage: libraryHasPeople ? "checklist" : "person.crop.circle.badge.plus"
			)
			.widgetURL(WidgetLink.addPerson.url)
		case .unavailable:
			message("Back soon", systemImage: "clock")
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(Text("Ages will be back soon", tableName: "Widget"))
		}
	}

	private func message(_ title: LocalizedStringKey, systemImage: String) -> some View {
		Label {
			Text(title, tableName: "Widget")
		} icon: {
			Image(systemName: systemImage)
		}
		.font(.headline)
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

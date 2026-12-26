import Core
import SwiftUI
import WidgetKit

/// The pinned people as photo tiles that fill the widget edge to edge, split into rows by `WidgetTileLayout`.
struct AgeWidgetContentView: View {
	let entry: AgeEntry
	let family: WidgetFamily

	/// The gap between tiles, which shows the widget background as a thin seam.
	private static let seam: CGFloat = 2

	var body: some View {
		switch entry.content {
		case .nobodyPinned(let libraryHasPeople):
			message(
				symbol: libraryHasPeople ? "checklist" : "plus", title: libraryHasPeople ? "Choose who to show" : "Add someone",
				caption: "Choose people in GrowingUp"
			)
			.widgetURL(WidgetLink.addPerson.url)
		case .unavailable:
			// The store cannot be read, such as before the first unlock after a restart; the widget retries by itself.
			message(symbol: "clock", title: "Ages will be back soon", caption: "The widget refreshes by itself.")
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(Text("Ages will be back soon. The widget refreshes by itself.", tableName: "Widget"))
		case .loaded(let persons):
			if family == .systemSmall {
				smallView(persons[0])
			} else {
				tiles(persons)
			}
		}
	}

	private func message(symbol: String, title: LocalizedStringKey, caption: LocalizedStringKey) -> some View {
		let isCompact = family == .systemSmall
		return VStack(spacing: isCompact ? 6 : 10) {
			Image(systemName: symbol)
				.font(.system(size: isCompact ? 16 : 20, weight: .semibold))
				.frame(width: isCompact ? 40 : 52, height: isCompact ? 40 : 52)
				.background { Circle().fill(.primary.opacity(0.1)) }
			Text(title, tableName: "Widget")
				.font(.system(size: isCompact ? 15 : 17, weight: .semibold))
			if !isCompact {
				Text(caption, tableName: "Widget")
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		}
		.multilineTextAlignment(.center)
		.lineLimit(2)
		.minimumScaleFactor(0.7)
		.padding(16)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
	}

	// One person over their photo, which `AgeWidgetBackground` supplies; the whole widget deep-links to them.
	private func smallView(_ person: WidgetPerson) -> some View {
		PersonTile(person: person, date: entry.date, family: family)
			.widgetURL(person.deepLinkURL)
	}

	// Rows of independently tappable tiles in pinned order, so each keeps its deep link.
	private func tiles(_ persons: [WidgetPerson]) -> some View {
		VStack(spacing: Self.seam) {
			ForEach(WidgetTileLayout.rows(count: persons.count, family: family), id: \.lowerBound) { row in
				HStack(spacing: Self.seam) {
					ForEach(persons[row]) { person in
						link(to: person)
					}
				}
			}
		}
	}

	private func link(to person: WidgetPerson) -> some View {
		Link(destination: person.deepLinkURL) {
			PersonTile(person: person, date: entry.date, family: family)
		}
		.buttonStyle(.plain)
	}
}

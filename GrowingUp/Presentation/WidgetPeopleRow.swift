import Core
import SwiftUI

/// One person on the "On widget" sheet: their picture, name and age beside the switch, which VoiceOver reads together
/// with the switch's state.
struct WidgetPeopleRow: View {
	let person: Person
	/// Their mosaic picture; nil while it loads, which shows their monogram.
	let picture: UIImage?
	let now: () -> Date
	@Binding var isOn: Bool
	@Environment(\.locale)
	private var locale

	private static let pictureSide: CGFloat = 40

	var body: some View {
		let age = AgeSummary(birthday: person.birthday, now: now(), finestUnit: .days).localizedCompact(locale: locale)
		Toggle(isOn: $isOn) {
			HStack(spacing: 12) {
				avatar
				VStack(alignment: .leading, spacing: 2) {
					Text(person.name)
						.lineLimit(1)
					Text(age)
						.font(.subheadline)
						.foregroundStyle(.secondary)
				}
			}
		}
		.accessibilityLabel(Text(verbatim: "\(person.name), \(age)"))
		.accessibilityIdentifier("widgetPeople.row")
	}

	private var avatar: some View {
		Group {
			if let picture {
				Image(uiImage: picture)
					.resizable()
					.scaledToFill()
			} else {
				PersonMonogram(id: person.id, name: person.name)
			}
		}
		.frame(width: Self.pictureSide, height: Self.pictureSide)
		.clipShape(.circle)
		.accessibilityHidden(true)
	}
}

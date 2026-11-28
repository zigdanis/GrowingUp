import Core
import SwiftUI

/// One person in the mosaic: their photo or monogram in the screen's portrait shape, with the name and the compact age in
/// the top-leading corner over a dark fade, as on the widget.
///
/// On another day the tile shows the person as they were then, their photo of that day fading in; someone not yet born
/// keeps their place as their monogram behind a dashed edge, with how long until they are born.
struct MosaicTile: View {
	static let cornerRadius: CGFloat = 22

	let person: Person
	/// The tile picture; nil while it loads.
	let picture: UIImage?
	let now: () -> Date
	/// The day the mosaic looks at; nil for the present, which counts on live.
	var referenceDay: CalendarDay?
	@Environment(\.locale)
	private var locale
	@Environment(\.colorScheme)
	private var colorScheme
	@Environment(\.calendar)
	private var calendar
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	var body: some View {
		Color.clear
			.overlay {
				if let picture {
					Image(uiImage: picture)
						.resizable()
						.scaledToFill()
						.id(ObjectIdentifier(picture))
						.transition(.opacity)
						.accessibilityHidden(true)
				} else {
					Rectangle().fill(.quaternary)
				}
			}
			.animation(reduceMotion || referenceDay == nil ? nil : .easeInOut(duration: 0.35), value: picture)
			.overlay {
				LinearGradient(
					stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.42)], startPoint: .top,
					endPoint: .bottom)
			}
			.overlay(alignment: .topLeading) { age }
			.clipShape(.rect(cornerRadius: Self.cornerRadius))
			.overlay {
				if isUnborn {
					RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
						.strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
				}
			}
			.contentShape(.rect(cornerRadius: Self.cornerRadius))
			.compositingGroup()
			.shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.22), radius: 13, y: 10)
	}

	/// Whether the person is not yet born on the day the mosaic looks at.
	private var isUnborn: Bool {
		guard let referenceDay else { return false }
		return referenceDay < person.birthDay(in: calendar)
	}

	@ViewBuilder private var age: some View {
		if let referenceDay {
			if isUnborn {
				let wait = TimeTravelFormat.span(from: referenceDay, to: person.birthDay(in: calendar), calendar: calendar)
				label(
					ageText: String(localized: "in \(wait.primary.localizedString(locale: locale))", locale: locale),
					accessibilityAge: String(localized: "born in \(wait.localizedCompact(locale: locale))", locale: locale))
			} else {
				// Another day reads in whole days, so nothing ticks.
				let summary = AgeSummary(birthday: person.birthday, now: referenceDay.endOfDay(in: calendar), finestUnit: .days, calendar: calendar)
				label(ageText: summary.primary.localizedString(locale: locale), accessibilityAge: summary.localizedCompact(locale: locale))
			}
		} else {
			// Ages count up only in their largest unit here, so the tile refreshes once a minute at most.
			TimelineView(.periodic(from: person.birthday, by: 60)) { _ in
				let summary = AgeSummary(birthday: person.birthday, now: now(), finestUnit: .minutes)
				label(ageText: summary.primary.localizedString(locale: locale), accessibilityAge: summary.localizedCompact(locale: locale))
			}
		}
	}

	/// The name over the age, read as "Alice, 5 years, 3 months".
	private func label(ageText: String, accessibilityAge: String) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(person.name)
				.font(.subheadline.bold())
				.lineLimit(1)
			Text(ageText)
				.font(.title2.bold())
				.lineLimit(1)
				.minimumScaleFactor(0.6)
		}
		.foregroundStyle(.white)
		.shadow(color: .black.opacity(0.5), radius: 2, y: 1)
		.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
		.padding(.horizontal, 14)
		.padding(.top, 14)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: "\(person.name), \(accessibilityAge)"))
	}
}

import Core
import SwiftUI

/// One person in the mosaic: their photo or monogram in the screen's portrait shape, with the name and the compact age in
/// the top-leading corner over a dark fade, as on the widget.
struct MosaicTile: View {
	static let cornerRadius: CGFloat = 22

	let person: Person
	/// The tile picture; nil while it loads.
	let picture: MosaicPicture?
	let now: () -> Date
	let referenceDay: CalendarDay?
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
					// Each picture carries its own hologram, framed to the tile, so a monogram fading out never takes it.
					Color.clear
						.overlay {
							Image(uiImage: picture.image)
								.resizable()
								.scaledToFill()
						}
						.clipped()
						.modifier(LaterPhotoHologram(amount: isLater ? 1 : 0))
						.animation(pictureAnimation, value: isLater)
						.id(ObjectIdentifier(picture.image))
						.transition(.opacity)
						.accessibilityHidden(true)
				} else {
					Rectangle().fill(.quaternary)
				}
			}
			.animation(pictureAnimation, value: picture?.image)
			.overlay {
				LinearGradient(
					stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.42)], startPoint: .top,
					endPoint: .bottom)
			}
			.overlay(alignment: .topLeading) { age }
			.clipShape(.rect(cornerRadius: Self.cornerRadius))
			.overlay {
				if shown?.isUnborn == true {
					RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
						.strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
				}
			}
			.contentShape(.rect(cornerRadius: Self.cornerRadius))
			.compositingGroup()
			.shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.22), radius: 13, y: 10)
	}

	/// The person on the chosen day; nil in the present.
	private var shown: PersonOnDay? {
		referenceDay.map { PersonOnDay(person: person, day: $0, calendar: calendar) }
	}

	private var isLater: Bool {
		shown?.isLater(picture?.pictureID) ?? false
	}

	private var pictureAnimation: Animation? {
		reduceMotion || referenceDay == nil ? nil : .easeInOut(duration: 0.35)
	}

	@ViewBuilder private var age: some View {
		if let shown {
			label(MosaicTileText(shown, pictureID: picture?.pictureID, locale: locale))
				// The countdown and the age stay separate views, so one never morphs into the other in an animation.
				.id(shown.isUnborn)
		} else {
			// Ages count up only in their largest unit here, so the tile refreshes once a minute at most.
			TimelineView(.periodic(from: person.birthday, by: 60)) { _ in
				let summary = AgeSummary(birthday: person.birthday, now: now(), finestUnit: .minutes)
				label(
					MosaicTileText(
						ageText: summary.primary.localizedString(locale: locale), accessibilityAge: summary.localizedCompact(locale: locale)))
			}
		}
	}

	private func label(_ text: MosaicTileText) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(person.name)
				.font(.subheadline.bold())
				.lineLimit(1)
			Text(text.ageText)
				.font(.title2.bold())
				.lineLimit(1)
				.minimumScaleFactor(0.6)
			if let photoText = text.photoText {
				Text(photoText)
					.font(.subheadline.weight(.semibold))
					.lineLimit(1)
					.minimumScaleFactor(0.7)
			}
		}
		.foregroundStyle(.white)
		.shadow(color: .black.opacity(0.5), radius: 2, y: 1)
		.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
		.padding(.horizontal, 14)
		.padding(.top, 14)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: "\(person.name), \(text.accessibilityAge)"))
	}
}

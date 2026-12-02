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
				if isUnborn {
					RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
						.strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
				}
			}
			.contentShape(.rect(cornerRadius: Self.cornerRadius))
			.compositingGroup()
			.shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.22), radius: 13, y: 10)
	}

	private var isLater: Bool {
		person.isPicture(picture?.pictureID, takenAfter: referenceDay, calendar: calendar)
	}

	/// When the shown photo was taken, for VoiceOver.
	private var laterPhotoLabel: String {
		guard let photo = person.photo(withPicture: picture?.pictureID) else { return "" }
		return TimeTravelFormat.photoAge(photo, of: person, locale: locale, calendar: calendar) ?? ""
	}

	private var pictureAnimation: Animation? {
		reduceMotion || referenceDay == nil ? nil : .easeInOut(duration: 0.35)
	}

	private var isUnborn: Bool {
		guard let referenceDay else { return false }
		return referenceDay < person.birthDay(in: calendar)
	}

	@ViewBuilder private var age: some View {
		if let referenceDay {
			if isUnborn {
				let wait = TimeTravelFormat.span(from: referenceDay, to: person.birthDay(in: calendar), calendar: calendar)
				label(
					ageText: String(localized: "in \(wait.primary.localizedString(locale: locale))", locale: locale), photoText: laterPhotoText,
					accessibilityAge: String(localized: "born in \(wait.localizedCompact(locale: locale))", locale: locale))
			} else {
				let summary = AgeSummary(birthday: person.birthday, now: referenceDay.endOfDay(in: calendar), finestUnit: .days, calendar: calendar)
				label(
					ageText: summary.primary.localizedString(locale: locale), photoText: laterPhotoText, accessibilityAge: accessibleAge(summary))
			}
		} else {
			// Ages count up only in their largest unit here, so the tile refreshes once a minute at most.
			TimelineView(.periodic(from: person.birthday, by: 60)) { _ in
				let summary = AgeSummary(birthday: person.birthday, now: now(), finestUnit: .minutes)
				label(ageText: summary.primary.localizedString(locale: locale), accessibilityAge: summary.localizedCompact(locale: locale))
			}
		}
	}

	/// Under the age, when the photo is from later: when it was taken, such as "photo 6 years".
	private var laterPhotoText: String? {
		guard isLater, !laterPhotoLabel.isEmpty else { return nil }
		return String(localized: "photo \(laterPhotoLabel)", locale: locale)
	}

	/// The shown day's age, and the photo's own when it is from later, which the line under the age says to the eye.
	private func accessibleAge(_ summary: AgeSummary) -> String {
		let age = summary.localizedCompact(locale: locale)
		guard isLater, !laterPhotoLabel.isEmpty else { return age }
		return "\(age), \(String(localized: "Photo from later: \(laterPhotoLabel)", locale: locale))"
	}

	private func label(ageText: String, photoText: String? = nil, accessibilityAge: String) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(person.name)
				.font(.subheadline.bold())
				.lineLimit(1)
			Text(ageText)
				.font(.title2.bold())
				.lineLimit(1)
				.minimumScaleFactor(0.6)
			if let photoText {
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
		.accessibilityLabel(Text(verbatim: "\(person.name), \(accessibilityAge)"))
	}
}

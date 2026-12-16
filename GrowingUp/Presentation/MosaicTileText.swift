import Foundation

/// What a mosaic tile says under the person's name, and what VoiceOver says after it.
struct MosaicTileText: Equatable {
	let ageText: String
	/// When the photo was taken while it is from later than the shown day, such as "photo 6 years".
	var photoText: String?
	let accessibilityAge: String
}

extension MosaicTileText {
	/// The text for a chosen day. After birth VoiceOver also names the later photo's age, which `photoText` says to the eye.
	init(_ shown: PersonOnDay, pictureID: UUID?, locale: Locale) {
		let summary = shown.summary
		let primary = summary.primary.localizedString(locale: locale)
		let compact = summary.localizedCompact(locale: locale)
		let laterPhoto = shown.laterPhotoLabel(pictureID, locale: locale)
		photoText = laterPhoto.map { String(localized: "photo \($0)", locale: locale) }
		if shown.isUnborn {
			ageText = String(localized: "in \(primary)", locale: locale)
			accessibilityAge = String(localized: "born in \(compact)", locale: locale)
		} else {
			ageText = primary
			let spokenPhoto = laterPhoto.map { String(localized: "Photo from later: \($0)", locale: locale) }
			accessibilityAge = [compact, spokenPhoto].compactMap { $0 }.joined(separator: ", ")
		}
	}
}

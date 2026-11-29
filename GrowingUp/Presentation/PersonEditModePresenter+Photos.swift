import Core
import Foundation

extension PersonEditModePresenter {
	func dateText(of draft: PersonPhotoDraft) -> String? {
		TimeTravelFormat.photoDate(
			precision: draft.precision, takenDay: draft.takenDay, ageYears: draft.ageYears, locale: locale, calendar: calendar)
	}

	func caption(of draft: PersonPhotoDraft) -> String {
		TimeTravelFormat.shortPhotoDate(
			precision: draft.precision, takenDay: draft.takenDay, ageYears: draft.ageYears, locale: locale, calendar: calendar)
	}

	func ageText(of draft: PersonPhotoDraft) -> String? {
		guard draft.precision != .age else { return nil }
		let birth = editor.birthDay
		guard let anchor = draft.photo.anchorDay(birthday: birth) else { return nil }
		guard anchor >= birth else { return String(localized: "Before birth", locale: locale) }
		let age = AgeSummary(birthday: editor.birthday, now: anchor.endOfDay(in: calendar), finestUnit: .days, calendar: calendar)
		return age.primary.localizedString(locale: locale)
	}

	func isPrimary(_ draft: PersonPhotoDraft) -> Bool {
		draft.id == editor.primaryPhotoID
	}

	func detailText(of draft: PersonPhotoDraft) -> String {
		[ageText(of: draft), isPrimary(draft) ? String(localized: "Latest", locale: locale) : nil].compactMap { $0 }
			.joined(separator: " · ")
	}

	func summaryText(of draft: PersonPhotoDraft) -> String {
		var parts = [dateText(of: draft) ?? String(localized: "Not dated", locale: locale)]
		if let age = ageText(of: draft) { parts.append(age) }
		if isPrimary(draft) { parts.append(String(localized: "Latest — Today & widget", locale: locale)) }
		return parts.joined(separator: " · ")
	}

	func ageChoice(_ years: Int) -> String {
		TimeTravelFormat.shortPhotoDate(precision: .age, takenDay: nil, ageYears: years, locale: locale, calendar: calendar)
	}

	var photoAges: ClosedRange<Int> { 0...editor.maximumPhotoAge }

	var earliestPhotoDay: CalendarDay { editor.birthDay.adding(months: -10) }

	var photoYears: ClosedRange<Int> { earliestPhotoDay.year...editor.photoToday.year }

	func startingAge(of draft: PersonPhotoDraft) -> Int {
		if let years = draft.ageYears { return min(max(years, photoAges.lowerBound), photoAges.upperBound) }
		let birth = editor.birthDay
		guard let anchor = draft.photo.anchorDay(birthday: birth), anchor > birth else {
			return photoAges.lowerBound
		}
		let years = calendar.dateComponents([.year], from: editor.birthday, to: anchor.endOfDay(in: calendar)).year ?? 0
		return min(max(years, photoAges.lowerBound), photoAges.upperBound)
	}

	func showPhotoDate() {
		guard let id = editor.selectedPhotoID else { return }
		show(.photoDate(id))
	}

	func removePhoto(id: UUID) {
		dismissPopover()
		clearStatusMessage()
		editor.removePhoto(id: id)
	}
}

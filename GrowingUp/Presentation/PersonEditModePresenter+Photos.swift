import Core
import Foundation

/// The photo timeline in edit mode: what its row, thumbnails and date card say about each photo, and the dating and
/// removal they offer.
extension PersonEditModePresenter {
	/// When `draft` was taken, such as "Apr 16, 2020", "June 2020", "2020" or "at 3 years"; nil while undated.
	func dateText(of draft: PersonPhotoDraft) -> String? {
		TimeTravelFormat.photoDate(
			precision: draft.precision, takenDay: draft.takenDay, ageYears: draft.ageYears, locale: locale, calendar: calendar)
	}

	/// A thumbnail's caption, such as "Apr 2020", "2020" or "Age 3".
	func caption(of draft: PersonPhotoDraft) -> String {
		TimeTravelFormat.shortPhotoDate(
			precision: draft.precision, takenDay: draft.takenDay, ageYears: draft.ageYears, locale: locale, calendar: calendar)
	}

	/// How old the person was in the photo, such as "1 month", or "Before birth"; nil while undated, and for a photo
	/// dated by age, whose date already says it.
	func ageText(of draft: PersonPhotoDraft) -> String? {
		guard draft.precision != .age else { return nil }
		let birth = editor.birthDay
		guard let anchor = draft.photo.anchorDay(birthday: birth, today: editor.photoToday, calendar: calendar) else { return nil }
		guard anchor >= birth else { return String(localized: "Before birth", locale: locale) }
		let age = AgeSummary(birthday: editor.birthday, now: anchor.endOfDay(in: calendar), finestUnit: .days, calendar: calendar)
		return age.primary.localizedString(locale: locale)
	}

	/// Whether `draft` is the primary photo, which stands for the person today and on the widget.
	func isPrimary(_ draft: PersonPhotoDraft) -> Bool {
		draft.id == editor.primaryPhotoID
	}

	/// Beside the date pill: the age in the photo and whether it is the latest, such as "1 month · Latest".
	func detailText(of draft: PersonPhotoDraft) -> String {
		[ageText(of: draft), isPrimary(draft) ? String(localized: "Latest", locale: locale) : nil].compactMap { $0 }
			.joined(separator: " · ")
	}

	/// The date card's live summary, such as "Apr 16, 2020 · 1 month · Latest — Today & widget".
	func summaryText(of draft: PersonPhotoDraft) -> String {
		var parts = [dateText(of: draft) ?? String(localized: "Not dated", locale: locale)]
		if let age = ageText(of: draft) { parts.append(age) }
		if isPrimary(draft) { parts.append(String(localized: "Latest — Today & widget", locale: locale)) }
		return parts.joined(separator: " · ")
	}

	/// An age on the date card's wheel, such as "3 years", or "Under 1" for a baby not a year old yet.
	func ageChoice(_ years: Int) -> String {
		TimeTravelFormat.shortPhotoDate(precision: .age, takenDay: nil, ageYears: years, locale: locale, calendar: calendar)
	}

	/// The ages a photo can be dated at: up to the person's age today, which moves on at midnight while edit mode stays
	/// open, and never beyond `PersonPhoto.maximumAgeYears`, which no save accepts.
	var photoAges: ClosedRange<Int> {
		let years = calendar.dateComponents([.year], from: editor.birthday, to: editor.photoToday.endOfDay(in: calendar)).year ?? 0
		return 0...min(max(0, years), PersonPhoto.maximumAgeYears)
	}

	/// The earliest day a photo can be dated on, ten months before birth, as for an ultrasound.
	var earliestPhotoDay: CalendarDay {
		min(editor.birthDay.adding(months: -10, calendar: calendar), editor.photoToday)
	}

	/// The years a photo can be dated in: from the year before birth, where an ultrasound may fall, to this year.
	var photoYears: ClosedRange<Int> {
		let thisYear = editor.photoToday.year
		return min(earliestPhotoDay.year, thisYear)...thisYear
	}

	/// The age a photo dated another way starts at on the age wheel: the one it was dated at, else the whole years the
	/// person was on its day, else 0, the youngest age, so a newborn's single choice is already made.
	func startingAge(of draft: PersonPhotoDraft) -> Int {
		if let years = draft.ageYears { return min(max(years, photoAges.lowerBound), photoAges.upperBound) }
		let birth = editor.birthDay
		guard let anchor = draft.photo.anchorDay(birthday: birth, today: editor.photoToday, calendar: calendar), anchor > birth else {
			return photoAges.lowerBound
		}
		let years = calendar.dateComponents([.year], from: editor.birthday, to: anchor.endOfDay(in: calendar)).year ?? 0
		return min(max(years, photoAges.lowerBound), photoAges.upperBound)
	}

	// MARK: - Actions

	/// Opens the date card of the selected photo.
	func showPhotoDate() {
		guard let id = editor.selectedPhotoID else { return }
		show(.photoDate(id))
	}

	/// Dates the photo with `id` by hand; a day matching the capture day the photo records keeps that as its source.
	func setPhotoDate(id: UUID, precision: PhotoDatePrecision, takenDay: CalendarDay?, ageYears: Int?) {
		let recorded = editor.photos.first { $0.id == id }?.exifDay
		let source: PhotoDateSource = precision == .day && takenDay != nil && takenDay == recorded ? .exif : .manual
		editor.updatePhotoDate(id: id, precision: precision, takenDay: takenDay, ageYears: ageYears, source: source)
	}

	/// Leaves the photo with `id` undated again, as when it was dated by mistake.
	func clearPhotoDate(id: UUID) {
		editor.updatePhotoDate(id: id, precision: .none, takenDay: nil, ageYears: nil, source: .unspecified)
	}

	/// Restores the capture day the photo with `id` records.
	func usePhotoDate(id: UUID) {
		guard let recorded = editor.photos.first(where: { $0.id == id })?.exifDay else { return }
		setPhotoDate(id: id, precision: .day, takenDay: recorded, ageYears: nil)
	}

	/// Removes the photo with `id` from the timeline, closing its card.
	func removePhoto(id: UUID) {
		dismissPopover()
		clearStatusMessage()
		editor.removePhoto(id: id)
	}
}

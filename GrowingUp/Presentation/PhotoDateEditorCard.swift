import Core
import SwiftUI

/// When a photo was taken, as closely as anyone knows: a day on the calendar, a month of a year, a year, or an age for a
/// photo only known as "about three". Every choice applies at once, the summary under it shows where the photo now
/// stands and whether it is the latest, the capture day the photo records can be restored, and a date set by mistake
/// can be cleared. Removal sits apart at the bottom.
///
/// Day, month and year reach back to ten months before birth, so an ultrasound can be dated the same way on each.
struct PhotoDateEditorCard: View {
	let mode: PersonEditModePresenter
	let photoID: UUID
	/// The way the photo is dated; an undated photo starts on the calendar.
	@State private var precision: PhotoDatePrecision
	/// The year whose months the month grid shows.
	@State private var monthGridYear: Int
	@Environment(\.locale)
	private var locale
	@Environment(\.haptics)
	private var haptics

	init(mode: PersonEditModePresenter, photoID: UUID) {
		self.mode = mode
		self.photoID = photoID
		let draft = mode.editor.photos.first { $0.id == photoID }
		let dated = draft?.precision ?? .none
		_precision = State(initialValue: dated == .none ? .day : dated)
		_monthGridYear = State(initialValue: draft?.takenDay?.year ?? mode.editor.photoToday.year)
	}

	var body: some View {
		if let draft = mode.editor.photos.first(where: { $0.id == photoID }) {
			ViewThatFits(in: .vertical) {
				content(draft)
				ScrollView { content(draft) }
					.scrollBounceBehavior(.basedOnSize)
			}
			.accessibilityIdentifier("editor.photoDate")
		}
	}

	private func content(_ draft: PersonPhotoDraft) -> some View {
		VStack(alignment: .leading, spacing: 12) {
			Text("When was this taken?")
				.font(.headline)
				.padding(.horizontal, 8)
			Picker("Precision", selection: $precision) {
				Text("Day").tag(PhotoDatePrecision.day)
				Text("Month").tag(PhotoDatePrecision.month)
				Text("Year").tag(PhotoDatePrecision.year)
				Text("Age").tag(PhotoDatePrecision.age)
			}
			.pickerStyle(.segmented)
			.accessibilityIdentifier("editor.photoDate.precision")
			// The age wheel shows an age at once, so choosing Age dates the photo at it: a newborn's only age, 0, needs no
			// scroll that could not happen.
			.onChange(of: precision) { _, newValue in
				guard newValue == .age, draft.precision != .age else { return }
				mode.setPhotoDate(id: photoID, precision: .age, takenDay: nil, ageYears: mode.startingAge(of: draft))
			}
			Group {
				switch precision {
				case .month: months(draft)
				case .year: years(draft)
				case .age: ages(draft)
				case .day, .none: days(draft)
				}
			}
			.frame(maxWidth: .infinity)
			Text(mode.summaryText(of: draft))
				.font(.subheadline)
				.foregroundStyle(.secondary)
				.padding(.horizontal, 8)
				.accessibilityIdentifier("editor.photoDate.summary")
			dateActions(draft)
			Divider()
			Button("Remove photo", systemImage: "trash", role: .destructive) {
				haptics.play(.photoRemoved)
				mode.removePhoto(id: photoID)
			}
			.padding(.horizontal, 8)
			.accessibilityIdentifier("editor.photoDate.remove")
		}
		.tint(Color(uiColor: .appColor))
	}

	/// Restoring the capture day the photo records, and clearing a date set by mistake.
	private func dateActions(_ draft: PersonPhotoDraft) -> some View {
		HStack(spacing: 16) {
			if let recorded = draft.exifDay, !(draft.precision == .day && draft.takenDay == recorded) {
				Button("Use photo date") {
					haptics.play(.selectionChanged)
					mode.usePhotoDate(id: photoID)
					precision = .day
					monthGridYear = recorded.year
				}
				.accessibilityIdentifier("editor.photoDate.useExif")
			}
			if draft.isDated {
				Button("Clear date") {
					haptics.play(.selectionChanged)
					mode.clearPhotoDate(id: photoID)
				}
				.foregroundStyle(.secondary)
				.accessibilityIdentifier("editor.photoDate.clear")
			}
		}
		.padding(.horizontal, 8)
	}

	// MARK: - Day

	private func days(_ draft: PersonPhotoDraft) -> some View {
		let calendar = mode.calendar
		let today = mode.editor.photoToday
		let selection = Binding<Date>(
			get: { ((draft.precision == .day ? draft.takenDay : nil) ?? draft.exifDay ?? today).startOfDay(in: calendar) },
			set: { mode.setPhotoDate(id: photoID, precision: .day, takenDay: CalendarDay(date: $0, calendar: calendar), ageYears: nil) })
		// A photo may predate the birth, as an ultrasound does, but never today. Today reaches to its last second, so a
		// day whose midnight a daylight saving change skips is still within it.
		let range = mode.earliestPhotoDay.startOfDay(in: calendar)...today.endOfDay(in: calendar)
		return VStack(spacing: 8) {
			DatePicker("Day", selection: selection, in: range, displayedComponents: .date)
				.datePickerStyle(.graphical)
				.labelsHidden()
				.accessibilityIdentifier("editor.photoDate.day")
			// The calendar opens on today, which a tap on it would not change: an undated photo is dated today here.
			if !draft.isDated {
				Button("Today") {
					haptics.play(.selectionChanged)
					mode.setPhotoDate(id: photoID, precision: .day, takenDay: today, ageYears: nil)
				}
				.buttonStyle(.bordered)
				.buttonBorderShape(.capsule)
				.accessibilityIdentifier("editor.photoDate.today")
			}
		}
	}

	// MARK: - Month

	private func months(_ draft: PersonPhotoDraft) -> some View {
		let today = mode.editor.photoToday
		let earliest = mode.earliestPhotoDay
		let years = mode.photoYears
		let formatter = DateFormatter()
		// Gregorian months, whatever calendar the device shows: the grid's months are the photo's Gregorian ones.
		formatter.calendar = Calendar(identifier: .gregorian)
		formatter.locale = locale
		let symbols = formatter.shortStandaloneMonthSymbols ?? []
		return VStack(spacing: 10) {
			HStack {
				Button("Previous year", systemImage: "chevron.left") { monthGridYear -= 1 }
					.labelStyle(.iconOnly)
					.disabled(monthGridYear <= years.lowerBound)
				Spacer()
				Text(verbatim: String(monthGridYear))
					.font(.headline.monospacedDigit())
				Spacer()
				Button("Next year", systemImage: "chevron.right") { monthGridYear += 1 }
					.labelStyle(.iconOnly)
					.disabled(monthGridYear >= years.upperBound)
			}
			.padding(.horizontal, 8)
			LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
				ForEach(1...12, id: \.self) { month in
					let day = CalendarDay(year: monthGridYear, month: month, day: 1)
					let isSelected = draft.precision == .month && draft.takenDay?.year == monthGridYear && draft.takenDay?.month == month
					choice(symbols.indices.contains(month - 1) ? symbols[month - 1] : String(month), isSelected: isSelected) {
						mode.setPhotoDate(id: photoID, precision: .month, takenDay: day, ageYears: nil)
					}
					.disabled(day > today || CalendarDay(year: earliest.year, month: earliest.month, day: 1) > day)
				}
			}
		}
		.accessibilityIdentifier("editor.photoDate.month")
	}

	// MARK: - Year

	private func years(_ draft: PersonPhotoDraft) -> some View {
		ScrollViewReader { proxy in
			ScrollView {
				LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
					ForEach(Array(mode.photoYears.reversed()), id: \.self) { year in
						choice(String(year), isSelected: draft.precision == .year && draft.takenDay?.year == year) {
							mode.setPhotoDate(id: photoID, precision: .year, takenDay: CalendarDay(year: year, month: 1, day: 1), ageYears: nil)
						}
						.id(year)
					}
				}
				.padding(2)
			}
			.frame(maxHeight: 200)
			.onAppear {
				if let year = draft.takenDay?.year { proxy.scrollTo(year, anchor: .center) }
			}
		}
		.accessibilityIdentifier("editor.photoDate.year")
	}

	// MARK: - Age

	private func ages(_ draft: PersonPhotoDraft) -> some View {
		let selection = Binding<Int>(
			get: { draft.ageYears ?? mode.startingAge(of: draft) },
			set: { mode.setPhotoDate(id: photoID, precision: .age, takenDay: nil, ageYears: $0) })
		return Picker("Age", selection: selection) {
			ForEach(Array(mode.photoAges), id: \.self) { years in
				Text(AgeUnitValue(value: years, unit: .years).localizedString(locale: locale)).tag(years)
			}
		}
		.pickerStyle(.wheel)
		.frame(maxHeight: 160)
		.accessibilityIdentifier("editor.photoDate.age")
	}

	/// A cell of the month or year grid, filled while it is the photo's date.
	private func choice(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
		Button {
			haptics.play(.selectionChanged)
			action()
		} label: {
			Text(verbatim: title)
				.font(.subheadline.weight(isSelected ? .bold : .medium).monospacedDigit())
				.lineLimit(1)
				.minimumScaleFactor(0.7)
				.frame(maxWidth: .infinity, minHeight: 36)
				.background(
					RoundedRectangle(cornerRadius: 10, style: .continuous)
						.fill(isSelected ? AnyShapeStyle(Color(uiColor: .appColor)) : AnyShapeStyle(.quaternary))
				)
				.foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}
}

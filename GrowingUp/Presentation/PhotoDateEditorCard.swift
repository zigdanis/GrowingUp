import Core
import SwiftUI

struct PhotoDateEditorCard: View {
	let mode: PersonEditModePresenter
	let photoID: UUID
	@State private var precision: PhotoDatePrecision
	@State private var monthGridYear: Int
	@State private var selectedAge: Int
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
		let dates = mode.editor.photoDates
		_monthGridYear = State(initialValue: dates.clampedYear(draft?.takenDay?.year ?? dates.today.year))
		_selectedAge = State(initialValue: draft.map(dates.startingAge(of:)) ?? dates.ages.lowerBound)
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
			.onChange(of: precision) { _, newValue in
				guard newValue == .age, draft.precision != .age else { return }
				selectedAge = mode.editor.photoDates.startingAge(of: draft)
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

	private func dateActions(_ draft: PersonPhotoDraft) -> some View {
		HStack(spacing: 16) {
			if let recorded = draft.exifDay, !draft.date.isDay(recorded) {
				Button("Use photo date") {
					haptics.play(.selectionChanged)
					mode.editor.setPhotoDate(id: photoID, to: .day(recorded))
					precision = .day
					monthGridYear = mode.editor.photoDates.clampedYear(recorded.year)
				}
				.accessibilityIdentifier("editor.photoDate.useExif")
			}
			if draft.isDated {
				Button("Clear date") {
					haptics.play(.selectionChanged)
					mode.editor.setPhotoDate(id: photoID, to: .undated)
					if precision == .age { precision = .day }
				}
				.foregroundStyle(.secondary)
				.accessibilityIdentifier("editor.photoDate.clear")
			}
		}
		.padding(.horizontal, 8)
	}

	private func days(_ draft: PersonPhotoDraft) -> some View {
		let calendar = mode.calendar
		let dates = mode.editor.photoDates
		let today = dates.today
		let selection = Binding<Date>(
			get: { dates.shownDay(of: draft).startOfDay(in: calendar) },
			set: { mode.editor.setPhotoDate(id: photoID, to: .day(CalendarDay(date: $0, calendar: calendar))) })
		let range = dates.earliestDay.startOfDay(in: calendar)...today.endOfDay(in: calendar)
		return VStack(spacing: 8) {
			DatePicker("Day", selection: selection, in: range, displayedComponents: .date)
				.datePickerStyle(.graphical)
				.labelsHidden()
				.accessibilityIdentifier("editor.photoDate.day")
			if !draft.date.isDay(today) {
				Button("Today") {
					haptics.play(.selectionChanged)
					mode.editor.setPhotoDate(id: photoID, to: .day(today))
				}
				.buttonStyle(.bordered)
				.buttonBorderShape(.capsule)
				.accessibilityIdentifier("editor.photoDate.today")
			}
		}
	}

	private func months(_ draft: PersonPhotoDraft) -> some View {
		let dates = mode.editor.photoDates
		let years = dates.years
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
					let firstDay = CalendarDay(year: monthGridYear, month: month, day: 1)
					let title = TimeTravelFormat.shortMonth(firstDay, locale: locale, calendar: mode.calendar)
					choice(title, isSelected: draft.date.isMonth(month, of: monthGridYear)) {
						mode.editor.setPhotoDate(id: photoID, to: .month(month, of: monthGridYear))
					}
					.disabled(!dates.allowsMonth(month, of: monthGridYear))
				}
			}
		}
		.accessibilityIdentifier("editor.photoDate.month")
	}

	private func years(_ draft: PersonPhotoDraft) -> some View {
		ScrollViewReader { proxy in
			ScrollView {
				LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
					ForEach(Array(mode.editor.photoDates.years.reversed()), id: \.self) { year in
						choice(String(year), isSelected: draft.date.isYear(year)) {
							mode.editor.setPhotoDate(id: photoID, to: .year(year))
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

	private func ages(_ draft: PersonPhotoDraft) -> some View {
		let selection = Binding<Int>(
			get: { mode.editor.photoDates.clampedAge(draft.precision == .age ? draft.ageYears ?? selectedAge : selectedAge) },
			set: { years in
				selectedAge = years
				mode.editor.setPhotoDate(id: photoID, to: .age(years))
			})
		return VStack(spacing: 8) {
			Picker("Age", selection: selection) {
				ForEach(Array(mode.editor.photoDates.ages), id: \.self) { years in
					Text(mode.ageChoice(years)).tag(years)
				}
			}
			.pickerStyle(.wheel)
			.frame(maxHeight: 160)
			.accessibilityIdentifier("editor.photoDate.age")
			if draft.precision != .age {
				Button("Set age") {
					haptics.play(.selectionChanged)
					mode.editor.setPhotoDate(id: photoID, to: .age(selectedAge))
				}
				.buttonStyle(.bordered)
				.buttonBorderShape(.capsule)
				.accessibilityIdentifier("editor.photoDate.setAge")
			}
		}
	}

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

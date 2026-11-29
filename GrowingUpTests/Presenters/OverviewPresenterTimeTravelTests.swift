import Core
import UIKit
import XCTest

@testable import GrowingUp

/// A person's page on another day: the age in whole days without ticking, birthdays named rather than celebrated, a
/// countdown before birth, and the photo of that day replacing the one before it without a flash.
@MainActor
final class OverviewPresenterTimeTravelTests: XCTestCase {
	private let today = CalendarDay(year: 2026, month: 11, day: 28)
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	func testAnotherDayCountsWholeDaysOverThatDay() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2025, month: 9, day: 15), today: today)
		XCTAssertTrue(presenter.isShifted)
		XCTAssertFalse(presenter.isUnborn)
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["5", "years", "and 3 months"])
		XCTAssertEqual(presenter.tickerText, "12 days · on September 15, 2025", "The days left, and the day in place of the seconds")
		XCTAssertEqual(presenter.birthdayText, "")
		XCTAssertEqual(presenter.footerText, "", "No dated photo to name")
		XCTAssertEqual(presenter.accessibilityAge, "5 years and 3 months, on September 15, 2025")
	}

	func testThePresentTicksAsBefore() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: date(2025, 9, 15, 12, 7, 33), referenceDay: CalendarDay(year: 2022, month: 1, day: 1), today: today)
		presenter.tick(person: child, now: date(2025, 9, 15, 12, 7, 33), referenceDay: nil, today: today)
		XCTAssertFalse(presenter.isShifted)
		XCTAssertEqual(presenter.tickerText, "12 days · 04:07:33")
		XCTAssertEqual(presenter.birthdayText, "Birthday in 261 days")
		XCTAssertEqual(presenter.footerText, "")
	}

	func testBeforeBirthTheAgeCountsDownToIt() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2019, month: 3, day: 1), today: today)
		XCTAssertTrue(presenter.isUnborn)
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["1", "year", "and 3 months"])
		XCTAssertEqual(presenter.tickerText, "on March 1, 2019")
		XCTAssertEqual(presenter.footerText, "Birthday · Jun 3, 2020")
		XCTAssertEqual(presenter.accessibilityAge, "born in 1 year, 3 months, on March 1, 2019")
	}

	func testTheDayOfBirthAndItsAnniversariesAreNamed() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2020, month: 6, day: 3), today: today)
		XCTAssertFalse(presenter.isUnborn)
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["0", "days", "Day of birth 🎂"])
		XCTAssertEqual(presenter.tickerText, "on June 3, 2020")
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2023, month: 6, day: 3), today: today)
		XCTAssertEqual([presenter.primaryValue, presenter.secondaryText], ["3", "Turned 3 years old 🎂"])
		XCTAssertEqual(presenter.tickerText, "on June 3, 2023")
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2027, month: 6, day: 3), today: today)
		XCTAssertEqual([presenter.primaryValue, presenter.secondaryText], ["7", "Turns 7 years old 🎂"])
	}

	func testALeapDayBirthdayFallsOnTheLastDayOfFebruary() {
		let presenter = makePresenter()
		let leapling = person(born: date(2020, 2, 29, 10))
		presenter.tick(person: leapling, now: now, referenceDay: CalendarDay(year: 2023, month: 2, day: 28), today: today)
		XCTAssertEqual(presenter.secondaryText, "Turned 3 years old 🎂")
	}

	func testOnlyThePresentCelebrates() {
		let presenter = makePresenter()
		let birthday = date(2026, 6, 3, 12)
		presenter.tick(person: child, now: birthday, isSelected: true)
		XCTAssertEqual(presenter.celebrationID, 1)
		presenter.tick(person: child, now: birthday, referenceDay: CalendarDay(year: 2024, month: 6, day: 3), today: today, isSelected: true)
		XCTAssertEqual(presenter.celebrationID, 1, "A birthday on another day is named, not celebrated")
		presenter.tick(person: child, now: birthday, isSelected: true)
		XCTAssertEqual(presenter.celebrationID, 2, "Back in the present on a birthday, the confetti plays again")
	}

	func testTheCaptionSaysWhenThePhotoShownWasTaken() async {
		let presenter = makePresenter()
		var person = child
		person.photos = [photo(precision: .month, takenDay: CalendarDay(year: 2021, month: 6, day: 1)), photo(precision: .none, takenDay: nil)]
		await show(person, on: CalendarDay(year: 2021, month: 8, day: 1), in: presenter)
		XCTAssertEqual(presenter.footerText, "Photo · June 2021")
		person.photos = [photo(precision: .age, ageYears: 3)]
		await show(person, on: CalendarDay(year: 2024, month: 1, day: 1), in: presenter)
		XCTAssertEqual(presenter.footerText, "Photo · at 3 years")
		person.photos = [photo(precision: .none, takenDay: nil)]
		await show(person, on: CalendarDay(year: 2024, month: 1, day: 1), in: presenter)
		XCTAssertEqual(presenter.footerText, "", "An undated photo has no date to show")
	}

	func testTheCaptionNamesThePhotoOnScreenWhileTheNextOneLoads() async {
		let earlier = photo(precision: .month, takenDay: CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(precision: .day, takenDay: CalendarDay(year: 2024, month: 1, day: 10))
		var person = child
		person.photos = [earlier, later]
		let started = AsyncStream.makeStream(of: Void.self)
		let gate = AsyncStream.makeStream(of: Void.self)
		var isGated = false
		let presenter = OverviewPresenter(
			loadImage: { _ in
				if isGated {
					started.continuation.yield()
					for await _ in gate.stream { break }
				}
				return UIImage()
			}, calendar: calendar, locale: Locale(identifier: "en"))
		await show(person, on: CalendarDay(year: 2022, month: 1, day: 1), in: presenter)
		XCTAssertEqual(presenter.footerText, "Photo · June 2021")

		isGated = true
		let day = CalendarDay(year: 2024, month: 5, day: 1)
		let loading = Task { await presenter.load(person: person, referenceDay: day, today: today) }
		for await _ in started.stream { break }
		presenter.tick(person: person, now: now, referenceDay: day, today: today)
		XCTAssertEqual(presenter.activePhotoID, earlier.appPicId)
		XCTAssertEqual(presenter.footerText, "Photo · June 2021", "The photo still on screen, not the one loading")

		gate.continuation.yield()
		await loading.value
		XCTAssertEqual(presenter.activePhotoID, later.appPicId)
		XCTAssertEqual(presenter.footerText, "Photo · Jan 10, 2024", "Named once it shows")

		await presenter.load(person: person, referenceDay: CalendarDay(year: 2019, month: 1, day: 1), today: today)
		presenter.tick(person: person, now: now, referenceDay: CalendarDay(year: 2019, month: 1, day: 1), today: today)
		XCTAssertEqual(presenter.footerText, "Birthday · Jun 3, 2020", "Before birth the caption is the birthday")
	}

	func testThePhotoOfTheDayReplacesTheOneShownOnlyOnceItHasLoaded() async {
		let earlier = photo(precision: .month, takenDay: CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(precision: .day, takenDay: CalendarDay(year: 2024, month: 1, day: 10))
		var person = child
		person.photos = [earlier, later]
		person.appPicId = later.appPicId
		let pictures = [earlier.appPicId: Self.picture(.systemTeal), later.appPicId: Self.picture(.systemOrange)]
		let started = AsyncStream.makeStream(of: Void.self)
		let gate = AsyncStream.makeStream(of: Void.self)
		var isGated = false
		var requests: [UUID] = []
		let presenter = OverviewPresenter(
			loadImage: { image in
				requests.append(image.id)
				if isGated {
					started.continuation.yield()
					for await _ in gate.stream { break }
				}
				return pictures[image.id] ?? UIImage()
			}, calendar: calendar, locale: Locale(identifier: "en"))
		await presenter.load(person: person, referenceDay: CalendarDay(year: 2022, month: 1, day: 1), today: today)
		XCTAssertEqual(presenter.activePhotoID, earlier.appPicId)
		XCTAssertTrue(presenter.image === pictures[earlier.appPicId])

		isGated = true
		let loading = Task { await presenter.load(person: person, referenceDay: CalendarDay(year: 2024, month: 5, day: 1), today: today) }
		for await _ in started.stream { break }
		XCTAssertTrue(presenter.image === pictures[earlier.appPicId], "The photo shown stays until the next one is ready")
		XCTAssertFalse(presenter.showsMonogram)
		gate.continuation.yield()
		await loading.value
		XCTAssertEqual(presenter.activePhotoID, later.appPicId)
		XCTAssertTrue(presenter.image === pictures[later.appPicId])

		isGated = false
		requests = []
		await presenter.load(person: person, referenceDay: CalendarDay(year: 2019, month: 1, day: 1), today: today)
		XCTAssertNil(presenter.image, "Before birth nobody's photo shows")
		XCTAssertNil(presenter.activePhotoID)
		XCTAssertTrue(presenter.showsMonogram)
		XCTAssertEqual(requests, [])
		await presenter.load(person: person, referenceDay: nil, today: today)
		XCTAssertEqual(presenter.activePhotoID, later.appPicId, "Today shows the latest photo")
	}

	func testAnotherDayCountsDownToNoBirthday() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: now)
		XCTAssertNotNil(presenter.birthdayStatus)
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2025, month: 9, day: 15), today: today)
		XCTAssertNil(presenter.birthdayStatus, "Another day has no next birthday to count down to")
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2019, month: 3, day: 1), today: today)
		XCTAssertNil(presenter.birthdayStatus)
		presenter.tick(person: child, now: now)
		XCTAssertNotNil(presenter.birthdayStatus, "Back in the present, the countdown returns")
	}

	func testVoiceOverNamesTheAgeOnceOnADayOfBirthOrAnAnniversary() {
		let presenter = makePresenter()
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2023, month: 6, day: 3), today: today)
		XCTAssertEqual(presenter.accessibilityAge, "Turned 3 years old 🎂, on June 3, 2023")
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2027, month: 6, day: 3), today: today)
		XCTAssertEqual(presenter.accessibilityAge, "Turns 7 years old 🎂, on June 3, 2027")
		presenter.tick(person: child, now: now, referenceDay: CalendarDay(year: 2020, month: 6, day: 3), today: today)
		XCTAssertEqual(presenter.accessibilityAge, "Day of birth 🎂, on June 3, 2020")
	}

	func testAPhotoAtAgeZeroIsUnderAYearOldAndThumbnailsNameTheAge() async {
		let presenter = makePresenter()
		var person = child
		person.photos = [photo(precision: .age, ageYears: 0)]
		await show(person, on: CalendarDay(year: 2020, month: 9, day: 1), in: presenter)
		XCTAssertEqual(presenter.footerText, "Photo · under a year old")
		let english = Locale(identifier: "en")
		func short(_ years: Int, _ locale: Locale) -> String {
			TimeTravelFormat.shortPhotoDate(precision: .age, takenDay: nil, ageYears: years, locale: locale, calendar: calendar)
		}
		XCTAssertEqual(short(0, english), "Under 1")
		XCTAssertEqual(short(1, english), "1 year")
		XCTAssertEqual(short(3, english), "3 years")
		XCTAssertEqual(short(3, Locale(identifier: "ru")), "3 года")
		XCTAssertEqual(short(5, Locale(identifier: "ru")), "5 лет")
	}

	func testDatesStayGregorianWhateverTheDevicesCalendar() {
		var buddhist = Calendar(identifier: .buddhist)
		buddhist.timeZone = TimeZone(secondsFromGMT: 0)!
		let day = CalendarDay(year: 2021, month: 11, day: 5)
		let english = Locale(identifier: "en")
		XCTAssertEqual(TimeTravelFormat.longDate(day, locale: english, calendar: buddhist), "November 5, 2021")
		XCTAssertEqual(TimeTravelFormat.monthYear(day, locale: english, calendar: buddhist), "November 2021")
		XCTAssertEqual(TimeTravelFormat.shortMonth(day, locale: english, calendar: buddhist), "Nov")
		XCTAssertEqual(TimeTravelFormat.date(day, locale: english, calendar: buddhist), "Nov 5, 2021")
	}

	// MARK: - Helpers

	private var now: Date { date(2026, 11, 28, 15) }

	private var child: Person { person(born: date(2020, 6, 3, 8)) }

	/// The page on `day`, with the photo of that day loaded, as the person's page shows it.
	private func show(_ person: Person, on day: CalendarDay, in presenter: OverviewPresenter) async {
		presenter.tick(person: person, now: now, referenceDay: day, today: today)
		await presenter.load(person: person, referenceDay: day, today: today)
	}

	private func makePresenter() -> OverviewPresenter {
		OverviewPresenter(loadImage: { _ in UIImage() }, calendar: calendar, locale: Locale(identifier: "en"))
	}

	private func person(born birthday: Date) -> Person {
		var person = Person.createPerson()
		person.birthday = birthday
		person.photos = []
		return person
	}

	private func photo(precision: PhotoDatePrecision, takenDay: CalendarDay? = nil, ageYears: Int? = nil) -> PersonPhoto {
		PersonPhoto(id: UUID(), appPicId: UUID(), precision: precision, takenDay: takenDay, ageYears: ageYears, addedAt: now)
	}

	private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
	}

	private static func picture(_ color: UIColor) -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		return UIGraphicsImageRenderer(size: CGSize(width: 9, height: 16), format: format).image { context in
			color.setFill()
			context.fill(CGRect(x: 0, y: 0, width: 9, height: 16))
		}
	}
}

/// Ages and anniversaries on a calendar whose years are not Gregorian ones.
extension OverviewPresenterTimeTravelTests {
	/// Born on January 1, 2000, the person turned 27 by the Islamic calendar on March 13, 2026, a year before their
	/// Gregorian 27th birthday: the page names that day, and on September 1, 2026, the edit mode's age wheel reaches 27,
	/// whose photo shows from that same day.
	func testTheAgeTheAnniversaryAndTheAgeWheelAgreeOnTheDevicesCalendar() {
		var islamic = Calendar(identifier: .islamicCivil)
		islamic.timeZone = TimeZone(secondsFromGMT: 0)!
		let english = Locale(identifier: "en")
		let presenter = OverviewPresenter(loadImage: { _ in UIImage() }, calendar: islamic, locale: english)
		let born = person(born: date(2000, 1, 1, 12))
		let september = CalendarDay(year: 2026, month: 9, day: 1)
		let anniversary = CalendarDay(year: 2026, month: 3, day: 13)
		presenter.tick(person: born, now: now, referenceDay: anniversary, today: september)
		XCTAssertEqual([presenter.primaryValue, presenter.secondaryText], ["27", "Turned 27 years old 🎂"])
		presenter.tick(person: born, now: now, referenceDay: anniversary.adding(days: -1), today: september)
		XCTAssertEqual(presenter.primaryValue, "26")
		presenter.tick(person: born, now: now, referenceDay: CalendarDay(year: 2027, month: 1, day: 1), today: september)
		XCTAssertNotEqual(presenter.secondaryText, "Turns 28 years old 🎂", "The Gregorian anniversary is no Islamic one")
		XCTAssertEqual(presenter.primaryValue, "27")

		let clock = { self.date(2026, 9, 1, 15) }
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(), loadImage: { _ in UIImage() }, now: clock, referenceClock: .ephemeral(now: clock, calendar: islamic))
		let editor = configurator.editor(person: born, onMutation: { _ in })
		let mode = PersonEditModePresenter(editor: editor, now: clock, calendar: islamic, locale: english, onCancel: {})
		XCTAssertEqual(mode.photoAges, 0...27)
		let atTwentySeven = photo(precision: .age, ageYears: 27)
		XCTAssertEqual(mode.startingAge(of: PersonPhotoDraft(atTwentySeven)), 27)
		XCTAssertEqual(atTwentySeven.anchorDay(birthday: born.birthDay(in: islamic), today: september, calendar: islamic), anniversary)
		let dayPhoto = photo(precision: .day, takenDay: anniversary)
		XCTAssertEqual(mode.startingAge(of: PersonPhotoDraft(dayPhoto)), 27, "A photo taken on the anniversary starts the wheel at it")
	}
}

/// Ages on the Japanese calendar, whose years restart with each era.
extension OverviewPresenterTimeTravelTests {
	/// Born on June 15, 1990, Heisei 2, and looked at on June 15, 2025, Reiwa 7: the person is 35, not the 5 years from
	/// Reiwa 2, 2020, that the year would name without its era, and the page names the anniversary.
	func testTheAgeCountsAcrossTheErasOfTheJapaneseCalendar() {
		var japanese = Calendar(identifier: .japanese)
		japanese.timeZone = TimeZone(secondsFromGMT: 0)!
		let english = Locale(identifier: "en")
		let born = person(born: date(1990, 6, 15, 8))
		let anniversary = CalendarDay(year: 2025, month: 6, day: 15)
		let end = anniversary.endOfDay(in: japanese)
		XCTAssertEqual(AgeCalculator.ageComponents(from: born.birthday, to: end, calendar: japanese).year, 35)
		let summary = AgeSummary(birthday: born.birthday, now: end, finestUnit: .days, calendar: japanese)
		XCTAssertEqual(summary.primary, AgeUnitValue(value: 35, unit: .years))
		XCTAssertEqual(born.birthDay(in: japanese).adding(years: 35, calendar: japanese), anniversary)

		let presenter = OverviewPresenter(loadImage: { _ in UIImage() }, calendar: japanese, locale: english)
		presenter.tick(person: born, now: now, referenceDay: anniversary, today: today)
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["35", "years", "Turned 35 years old 🎂"])
		presenter.tick(person: born, now: date(2025, 6, 15, 15))
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit], ["35", "years"], "The present counts the same years")
		XCTAssertEqual(presenter.secondaryText, "Turns 35 years old today 🎂")
		presenter.tick(person: born, now: date(2025, 6, 20, 12))
		XCTAssertEqual(presenter.birthdayText, "Birthday in 360 days", "The next birthday falls in Reiwa 8, 2026, not Reiwa 2")
	}
}

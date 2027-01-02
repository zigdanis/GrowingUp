import Core
import XCTest

@testable import GrowingUp

@MainActor
final class OverviewPresenterTests: XCTestCase {
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	func testChildLeadsWithYearsThenMonthsAndTheExactRemainder() {
		let presenter = makePresenter()
		presenter.tick(person: person(born: date(2020, 6, 3, 8)), now: date(2025, 9, 15, 12, 7, 33))
		XCTAssertEqual(presenter.primaryValue, "5")
		XCTAssertEqual(presenter.primaryUnit, "years")
		XCTAssertEqual(presenter.secondaryText, "and 3 months")
		XCTAssertEqual(presenter.tickerText, "12 days · 04:07:33")
		XCTAssertEqual(presenter.birthdayText, "Birthday in 261 days")
		XCTAssertEqual(presenter.accessibilityAge, "5 years and 3 months, Birthday in 261 days")
	}

	func testOnlyTheTickerChangesFromSecondToSecond() {
		let presenter = makePresenter()
		let child = person(born: date(2020, 6, 3, 8))
		presenter.tick(person: child, now: date(2025, 9, 15, 12, 7, 33))
		let summary = presenter.summary
		presenter.tick(person: child, now: date(2025, 9, 15, 12, 7, 34))
		XCTAssertEqual(presenter.summary, summary)
		XCTAssertEqual(presenter.secondaryText, "and 3 months")
		XCTAssertEqual(presenter.tickerText, "12 days · 04:07:34")
	}

	func testNewbornCountsInDaysHoursAndMinutes() {
		let presenter = makePresenter()
		let newborn = person(born: date(2026, 1, 10, 10, 7, 30))
		presenter.tick(person: newborn, now: date(2026, 1, 12, 14, 20, 45))
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["2", "days", "and 4 hours"])
		XCTAssertEqual(presenter.tickerText, "04:13:15")
		XCTAssertEqual(presenter.birthdayText, "Birthday in 363 days")
		presenter.tick(person: newborn, now: date(2026, 1, 10, 13, 20, 45))
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit, presenter.secondaryText], ["3", "hours", "and 13 minutes"])
		XCTAssertEqual(presenter.tickerText, "03:13:15")
		// The day of birth is not a birthday someone turns an age on.
		XCTAssertEqual(presenter.birthdayText, "Birthday today 🎂")
		XCTAssertEqual(presenter.accessibilityAge, "3 hours and 13 minutes, Birthday today 🎂")
		presenter.tick(person: newborn, now: date(2026, 1, 10, 10, 7, 30))
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit], ["0", "minutes"])
		XCTAssertNil(presenter.secondaryText)
		XCTAssertEqual(presenter.tickerText, "00:00:00")
	}

	func testBirthdayAnnouncesTheAgeBeingTurnedAllDay() {
		let presenter = makePresenter()
		let child = person(born: date(2020, 1, 16, 6, 30))
		// Before the birth time the age still reads 6 years.
		presenter.tick(person: child, now: date(2027, 1, 16, 3))
		XCTAssertEqual([presenter.primaryValue, presenter.primaryUnit], ["6", "years"])
		XCTAssertEqual(presenter.secondaryText, "Turns 7 years old today 🎂")
		XCTAssertEqual(presenter.tickerText, "30 days · 20:30:00")
		XCTAssertEqual(presenter.birthdayText, "Birthday today 🎂")
		XCTAssertEqual(presenter.accessibilityAge, "6 years, Turns 7 years old today 🎂")
		presenter.tick(person: child, now: date(2027, 1, 16, 8))
		XCTAssertEqual(presenter.primaryValue, "7")
		XCTAssertEqual(presenter.secondaryText, "Turns 7 years old today 🎂")
		XCTAssertEqual(presenter.tickerText, "0 days · 01:30:00")
		presenter.tick(person: person(born: date(2026, 1, 16, 6, 30)), now: date(2027, 1, 16, 8))
		XCTAssertEqual(presenter.secondaryText, "Turns 1 year old today 🎂")
		// Hours are too fine to follow years, so the ticker carries them.
		presenter.tick(person: child, now: date(2027, 1, 17))
		XCTAssertNil(presenter.secondaryText)
		XCTAssertEqual(presenter.tickerText, "0 days · 17:30:00")
		XCTAssertEqual(presenter.birthdayText, "Birthday in 364 days")
	}

	func testBirthdayLineSwitchesUnitsAsMidnightApproaches() {
		let child = person(born: date(2020, 1, 16, 6))
		let midnight = date(2027, 1, 16)
		for (identifier, prefix, today, durations) in [
			(
				"en", "Birthday in ", "Birthday today 🎂",
				["15 days", "14 days", "1 day", "24 hours", "1 hour", "60 minutes", "1 minute", "59 seconds", "30 seconds", "1 second"]
			),
			(
				"ru", "До дня рождения: ", "Сегодня день рождения 🎂",
				["15 дней", "14 дней", "1 день", "24 часа", "1 час", "60 минут", "1 минута", "59 секунд", "30 секунд", "1 секунда"]
			)
		] {
			let presenter = OverviewPresenter(calendar: calendar, locale: Locale(identifier: identifier))
			let remaining: [TimeInterval] = [86_400 * 15, 86_400 * 14, 86_400, 86_399, 3_600, 3_599, 60, 59, 30, 1]
			for (seconds, duration) in zip(remaining, durations) {
				presenter.tick(person: child, now: midnight.addingTimeInterval(-seconds))
				XCTAssertEqual(presenter.birthdayText, prefix + duration, "\(identifier): \(seconds) seconds remaining")
			}
			presenter.tick(person: child, now: midnight)
			XCTAssertEqual(presenter.birthdayText, today)
		}
	}

	func testTheBirthdayCelebratesAtMidnightAndOnEveryArrivalButNotOnEveryTick() {
		let presenter = makePresenter()
		let child = person(born: date(2020, 1, 16, 6))
		presenter.tick(person: child, now: date(2027, 1, 15, 23, 59, 30), isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 0)
		presenter.tick(person: child, now: date(2027, 1, 16), isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 1)
		let later = date(2027, 1, 16, 0, 1)
		presenter.tick(person: child, now: later, isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 1, "Timer ticks must not restart the burst")
		presenter.tick(person: child, now: later, isSelected: false)
		presenter.tick(person: child, now: later, isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 2)
	}

	func testBirthdayTrackingCanBeTurnedOffAndBackOnWithoutChangingTheAge() {
		let presenter = makePresenter()
		var child = person(born: date(2020, 6, 3, 8))
		let now = date(2025, 9, 15, 12, 7, 33)
		presenter.tick(person: child, now: now)
		let summary = presenter.summary
		let ticker = presenter.tickerText
		child.celebratesBirthdays = false
		presenter.tick(person: child, now: now)
		XCTAssertEqual(presenter.birthdayText, "")
		XCTAssertEqual(presenter.accessibilityAge, "5 years and 3 months")
		XCTAssertEqual(presenter.summary, summary)
		XCTAssertEqual(presenter.tickerText, ticker)
		child.celebratesBirthdays = true
		presenter.tick(person: child, now: now)
		XCTAssertEqual(presenter.birthdayText, "Birthday in 261 days")
		XCTAssertEqual(presenter.accessibilityAge, "5 years and 3 months, Birthday in 261 days")
	}

	private func makePresenter() -> OverviewPresenter {
		OverviewPresenter(loadImage: { _ in UIImage() }, calendar: calendar, locale: Locale(identifier: "en"))
	}

	private func person(born birthday: Date) -> Person {
		var person = Person.createPerson()
		person.birthday = birthday
		return person
	}

	private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
	}
}

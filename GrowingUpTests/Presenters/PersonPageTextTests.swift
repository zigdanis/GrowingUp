import Core
import XCTest

@testable import GrowingUp

final class PersonPageTextTests: XCTestCase {
	private let locale = Locale(identifier: "en")
	private let today = CalendarDay(year: 2026, month: 11, day: 28)
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	func testTheSameBirthdayReadsDifferentlyLiveAndOnAChosenDay() {
		let morning = calendar.date(from: DateComponents(year: 2026, month: 6, day: 3, hour: 3))!
		let live = PersonPageText(child, now: morning, calendar: calendar, locale: locale)
		XCTAssertEqual(live.secondaryText, "Turns 6 years old today 🎂")
		XCTAssertEqual(live.birthdayText, "Birthday today 🎂")
		XCTAssertEqual(live.accessibilityAge, "5 years, Turns 6 years old today 🎂", "Before the birth time the age is still 5")

		let chosen = text(on: CalendarDay(year: 2026, month: 6, day: 3))
		XCTAssertEqual(chosen.secondaryText, "Turned 6 years old 🎂")
		XCTAssertEqual(chosen.birthdayText, "")
		XCTAssertEqual(chosen.accessibilityAge, "Turned 6 years old 🎂, on June 3, 2026")
	}

	func testABirthdayIsStillNamedWithoutBirthdayTracking() {
		var person = child
		person.celebratesBirthdays = false
		let noon = calendar.date(from: DateComponents(year: 2026, month: 6, day: 3, hour: 12))!
		let text = PersonPageText(person, now: noon, calendar: calendar, locale: locale)
		XCTAssertEqual(text.secondaryText, "Turns 6 years old today 🎂")
		XCTAssertEqual(text.birthdayText, "")
	}

	func testABirthdayOnTodayItselfIsNotYetPast() {
		let birthday = CalendarDay(year: 2026, month: 6, day: 3)
		XCTAssertEqual(text(on: birthday, today: birthday).secondaryText, "Turns 6 years old 🎂")
	}

	func testDaysAreNotRepeatedOnceTheAgeItselfCountsThem() {
		let text = text(on: CalendarDay(year: 2020, month: 6, day: 13))
		XCTAssertEqual(text.summary.primary, AgeUnitValue(value: 10, unit: .days))
		XCTAssertNil(text.secondaryText)
		XCTAssertEqual(text.tickerText, "on June 13, 2020")
		XCTAssertEqual(text.accessibilityAge, "10 days, on June 13, 2020")
	}

	private var child: Person {
		var person = Person.createPerson()
		person.birthday = calendar.date(from: DateComponents(year: 2020, month: 6, day: 3, hour: 8))!
		return person
	}

	private func text(on day: CalendarDay, today: CalendarDay? = nil) -> PersonPageText {
		PersonPageText(PersonOnDay(person: child, day: day, calendar: calendar), today: today ?? self.today, locale: locale)
	}
}

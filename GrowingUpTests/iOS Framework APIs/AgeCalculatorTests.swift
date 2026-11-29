//
//  AgeCalculatorTests.swift
//  GrowingUpTests
//
//  Created by zigdanis on 14/04/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import XCTest

@testable import Core

class AgeCalculatorTests: XCTestCase {

	func test_AgeForDateContainingAllComponents() {
		// Given
		let then = DateComponents(year: 1989, month: 12, day: 6, hour: 6, minute: 15, second: 20)
		let now = DateComponents(year: 2019, month: 4, day: 14, hour: 20, minute: 34, second: 40)
		let components = Calendar.current.dateComponents(
			[.year, .month, .day, .hour, .minute, .second], from: then, to: now)
		let expectedAge = "29 years 4 months 8 days 14 hours 19 minutes 20 seconds"
		// When
		let age = AgeCalculator.ageString(for: components)
		// Then
		XCTAssertEqual(age, expectedAge, "Failed to receive expected age string")
	}

}

/// The Japanese calendar, whose years restart with each era, so a year names a single year only with its era.
extension AgeCalculatorTests {
	private var japanese: Calendar {
		var calendar = Calendar(identifier: .japanese)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	private func gregorianDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
	}

	/// Born on June 15, 1990, Heisei 2: on June 15, 2025, Reiwa 7, the person is 35, not the 5 years since Reiwa 2, 2020.
	func testAnAgeCountsAcrossTheErasOfTheJapaneseCalendar() {
		let birthday = gregorianDate(1990, 6, 15, 8)
		let now = gregorianDate(2025, 6, 15, 12)
		let components = AgeCalculator.ageComponents(from: birthday.addingTimeInterval(0.75), to: now.addingTimeInterval(0.25), calendar: japanese)
		XCTAssertEqual(components.year, 35)
		XCTAssertEqual(components.month, 0)
		XCTAssertEqual(components.hour, 4)
		XCTAssertEqual(components.second, 0, "Both dates are truncated to whole seconds")
		XCTAssertEqual(AgeSummary(birthday: birthday, now: now, calendar: japanese).primary, AgeUnitValue(value: 35, unit: .years))
		XCTAssertEqual(
			AgeSummary.nextChangeDate(birthday: birthday, after: now, finestUnit: .days, calendar: japanese), gregorianDate(2025, 6, 16, 8),
			"The next day at the birth time, in 2025")
	}

	/// The birthday picked as June 15, 1990 on a device showing the Japanese calendar is saved as that day, not as Reiwa 2,
	/// 2020.
	func testAPickedBirthdayKeepsItsEraOnTheJapaneseCalendar() {
		let picked = gregorianDate(1990, 6, 15)
		let time = gregorianDate(2026, 11, 28, 9)
		let parameters = AddPersonParameters(name: "Mia", dayOfBirth: picked, timeOfBirth: time, appImage: nil, widgetImage: nil, isOnWidget: false)
		XCTAssertEqual(parameters.combinedDate(in: japanese), gregorianDate(1990, 6, 15, 9))
		XCTAssertNotNil(parameters.dateComponents(in: japanese).era)
		let status = BirthdayStatus(birthday: gregorianDate(1990, 6, 15, 8), now: gregorianDate(2025, 6, 1), calendar: japanese)
		XCTAssertEqual(status.date, gregorianDate(2025, 6, 15), "The coming birthday falls in Reiwa 7, 2025")
		XCTAssertEqual(status.daysRemaining, 14)
	}
}

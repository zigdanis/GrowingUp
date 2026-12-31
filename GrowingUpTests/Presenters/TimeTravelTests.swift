import Core
import XCTest

@testable import GrowingUp

@MainActor
final class TimeTravelTests: XCTestCase {
	private lazy var defaults: UserDefaults = {
		let suite = "TimeTravelTests.\(UUID().uuidString)"
		addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
		return UserDefaults(suiteName: suite)!
	}()
	private let now = Date(timeIntervalSince1970: 1_795_878_000)
	private var people: [Person] = []
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	func testTheDockFoldsIntoTheCapsuleAndGoesAwayInThePresent() {
		let timeTravel = makeTimeTravel(over: [person(born: date(2018, 4, 2, 12)), person(born: date(2021, 9, 9, 12))])
		XCTAssertEqual(timeTravel.dock, .closed)
		timeTravel.open()
		XCTAssertEqual(timeTravel.dock, .open)
		timeTravel.collapse()
		XCTAssertEqual(timeTravel.dock, .closed, "In the present, the ruler leaves only the clock button")
		timeTravel.open()
		timeTravel.select(CalendarDay(year: 2020, month: 1, day: 1))
		timeTravel.collapse()
		XCTAssertEqual(timeTravel.dock, .capsule, "Another day can never hide")
		timeTravel.returnToToday()
		XCTAssertEqual(timeTravel.dock, .closed)
		XCTAssertNil(timeTravel.clock.day)
	}

	func testAFlingStillSettlingAfterTodayChangesNothing() {
		let timeTravel = makeTimeTravel(over: [person(born: date(2018, 4, 2, 12))])
		timeTravel.open()
		timeTravel.selectFromRuler(CalendarDay(year: 2020, month: 5, day: 5))
		timeTravel.returnToToday()
		XCTAssertEqual(timeTravel.dock, .closed)

		timeTravel.selectFromRuler(CalendarDay(year: 2020, month: 5, day: 9))

		XCTAssertNil(timeTravel.clock.day, "The app stays in the present")
		XCTAssertFalse(timeTravel.clock.isShifted)
		XCTAssertEqual(timeTravel.dock, .closed, "and no shifted day hides behind the closed dock")
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "Nothing is written")
	}

	func testAFlingStillSettlingAfterCollapseKeepsTheDayTheDockFoldedOn() {
		let timeTravel = makeTimeTravel(over: [person(born: date(2018, 4, 2, 12))])
		timeTravel.open()
		timeTravel.selectFromRuler(CalendarDay(year: 2020, month: 5, day: 5))
		timeTravel.collapse()
		XCTAssertEqual(timeTravel.dock, .capsule)

		timeTravel.selectFromRuler(CalendarDay(year: 2020, month: 5, day: 9))

		XCTAssertEqual(timeTravel.clock.day, CalendarDay(year: 2020, month: 5, day: 5), "The capsule's day stays")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
		XCTAssertEqual(timeTravel.dock, .capsule)
	}

	func testAShiftedDaySetWithTheDockClosedShowsInTheCapsule() {
		let timeTravel = makeTimeTravel(over: [person(born: date(2018, 4, 2, 12))])
		XCTAssertEqual(timeTravel.dock, .closed)

		timeTravel.select(CalendarDay(year: 2020, month: 5, day: 5))

		XCTAssertEqual(timeTravel.dock, .capsule, "Another day can never hide")
		timeTravel.select(nil)
		XCTAssertEqual(timeTravel.dock, .closed, "The present needs no capsule")
	}

	func testTheRangeFollowsThePeopleAndNormalizingMovesTheDayIntoIt() {
		let younger = person(born: date(2018, 4, 2, 12))
		let timeTravel = makeTimeTravel(over: [person(born: date(2010, 1, 1, 12)), younger])
		timeTravel.select(CalendarDay(year: 1962, month: 5, day: 5))
		people = [younger]
		XCTAssertEqual(timeTravel.range?.lowerBound, CalendarDay(year: 1968, month: 4, day: 2))
		XCTAssertEqual(timeTravel.clock.day, CalendarDay(year: 1962, month: 5, day: 5), "The day waits to be normalized")
		timeTravel.normalize()
		XCTAssertEqual(timeTravel.clock.day, CalendarDay(year: 1968, month: 4, day: 2))
		XCTAssertEqual(timeTravel.dock, .capsule)
	}

	func testNormalizingWithoutPeopleClosesEvenAnOpenDock() {
		let timeTravel = makeTimeTravel(over: [person(born: date(2018, 4, 2, 12))])
		timeTravel.open()
		timeTravel.select(CalendarDay(year: 2020, month: 5, day: 5))
		people = []
		timeTravel.normalize()
		XCTAssertNil(timeTravel.range)
		XCTAssertNil(timeTravel.clock.day)
		XCTAssertEqual(timeTravel.dock, .closed)
	}

	private func makeTimeTravel(over people: [Person]) -> TimeTravel {
		self.people = people
		let clock = ReferenceClock(defaults: defaults, now: { [now] in now }, calendar: calendar)
		return TimeTravel(clock: clock, people: { [unowned self] in self.people })
	}

	private func person(born birthday: Date) -> Person {
		var person = Person.createPerson()
		person.birthday = birthday
		return person
	}

	private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
	}
}

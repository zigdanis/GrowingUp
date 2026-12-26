import Core
import XCTest

@testable import GrowingUp

@MainActor
final class ReferenceClockTests: XCTestCase {
	private lazy var defaults: UserDefaults = {
		let suite = "ReferenceClockTests.\(UUID().uuidString)"
		addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
		return UserDefaults(suiteName: suite)!
	}()
	private let now = Date(timeIntervalSince1970: 1_795_878_000)
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		return calendar
	}

	func testStartsInThePresentWithNothingSaved() {
		let clock = makeClock()
		XCTAssertNil(clock.day)
		XCTAssertFalse(clock.isShifted)
		XCTAssertFalse(clock.didLaunchShifted)
		XCTAssertEqual(clock.today, CalendarDay(year: 2026, month: 11, day: 28))
		XCTAssertEqual(clock.currentDay, clock.today)
	}

	func testAShiftedDaySurvivesARelaunchAndSaysSoOnce() {
		let past = CalendarDay(year: 2021, month: 11, day: 5)
		let clock = makeClock()
		clock.set(past, range: range)
		XCTAssertEqual(clock.day, past)
		XCTAssertFalse(clock.didLaunchShifted, "Moving the ruler is no relaunch")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")

		let relaunched = makeClock()
		XCTAssertEqual(relaunched.day, past)
		XCTAssertTrue(relaunched.didLaunchShifted)
		relaunched.acknowledgeRelaunch()
		XCTAssertFalse(relaunched.didLaunchShifted)
		XCTAssertEqual(relaunched.day, past, "The reminder leaves the day as it is")
	}

	func testTodayOrNoDayReturnsToThePresentAndForgetsTheSavedDay() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: range)
		clock.set(clock.today, range: range)
		XCTAssertNil(clock.day)
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey))
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: range)
		clock.set(nil, range: range)
		XCTAssertNil(clock.day)
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: nil)
		XCTAssertNil(clock.day, "Without anyone to look at there is no other day")
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: range)
		clock.resetToToday()
		XCTAssertNil(clock.day)
	}

	func testADayIsKeptWithinTheRange() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 1990, month: 1, day: 1), range: range)
		XCTAssertEqual(clock.day, range.lowerBound)
		clock.set(CalendarDay(year: 2040, month: 1, day: 1), range: range)
		XCTAssertEqual(clock.day, range.upperBound)
	}

	func testASavedPastDayBecomingTodayOrLeavingTheRangeIsNormalized() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 2019, month: 3, day: 1), range: range)
		let narrower = CalendarDay(year: 2020, month: 6, day: 1)...range.upperBound
		clock.normalize(range: narrower)
		XCTAssertEqual(clock.day, narrower.lowerBound, "The eldest was removed: the day moves to the new start")
		XCTAssertEqual(makeClock().day, narrower.lowerBound, "and is kept there")
		clock.normalize(range: nil)
		XCTAssertNil(clock.day, "Nobody left to look at")
	}

	func testTheRangeRunsFromFiftyYearsBeforeTheEldestBirthToFiftyYearsAhead() {
		let today = CalendarDay(year: 2026, month: 11, day: 28)
		XCTAssertNil(ReferenceClock.range(for: [], today: today, calendar: calendar))
		let range = ReferenceClock.range(for: [person(born: date(2020, 6, 3, 8)), person(born: date(1958, 2, 1, 12))], today: today, calendar: calendar)
		XCTAssertEqual(range, CalendarDay(year: 1908, month: 2, day: 1)...CalendarDay(year: 2076, month: 11, day: 28))
	}

	func testTestsAndUITestLaunchesNeverKeepADay() {
		// The app may have left a day on a reused simulator.
		let key = ReferenceClock.dayKey
		let saved = UserDefaults.standard.string(forKey: key)
		UserDefaults.standard.removeObject(forKey: key)
		addTeardownBlock { UserDefaults.standard.set(saved, forKey: key) }
		let clock = ReferenceClock(now: { [now] in now }, calendar: calendar)
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: range)
		XCTAssertNil(UserDefaults.standard.string(forKey: ReferenceClock.dayKey), "Only the live app writes the app's own defaults")
		XCTAssertFalse(ReferenceClock(now: { [now] in now }, calendar: calendar).isShifted)
	}

	func testTheDockFoldsIntoTheCapsuleAndGoesAwayInThePresent() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12)), person(born: date(2021, 9, 9, 12))])
		XCTAssertEqual(presenter.timeTravelDock, .closed)
		presenter.openTimeTravel()
		XCTAssertEqual(presenter.timeTravelDock, .open)
		presenter.collapseTimeTravel()
		XCTAssertEqual(presenter.timeTravelDock, .closed, "In the present, the ruler leaves only the clock button")
		presenter.openTimeTravel()
		presenter.setReferenceDay(CalendarDay(year: 2020, month: 1, day: 1))
		presenter.collapseTimeTravel()
		XCTAssertEqual(presenter.timeTravelDock, .capsule, "Another day can never hide")
		presenter.returnToToday()
		XCTAssertEqual(presenter.timeTravelDock, .closed)
		XCTAssertNil(presenter.referenceClock.day)
	}

	func testRemovingTheEldestMovesASavedDayToTheNewStart() async {
		let eldest = person(born: date(2010, 1, 1, 12))
		let younger = person(born: date(2018, 4, 2, 12))
		let presenter = await loadedPresenter([eldest, younger])
		presenter.setReferenceDay(CalendarDay(year: 1962, month: 5, day: 5))
		XCTAssertEqual(presenter.referenceRange?.lowerBound, CalendarDay(year: 1960, month: 1, day: 1), "Fifty years before the eldest")
		presenter.apply(.removed(eldest), from: nil)
		XCTAssertEqual(presenter.referenceClock.day, CalendarDay(year: 1968, month: 4, day: 2))
		XCTAssertEqual(presenter.timeTravelDock, .capsule)
		presenter.apply(.removed(younger), from: nil)
		XCTAssertNil(presenter.referenceClock.day, "Without people, the app is in the present")
		XCTAssertEqual(presenter.timeTravelDock, .closed)
	}

	func testASavedDaySurvivesAFailedRead() async {
		let saved = CalendarDay(year: 2021, month: 11, day: 5)
		makeClock().set(saved, range: range)
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .failure(.coreDataFetchFailed)
		let clock = makeClock()
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, now: { [now] in now }, referenceClock: clock), reloadWidgets: {})
		await presenter.load()
		presenter.normalizeReferenceDay()
		XCTAssertEqual(clock.day, saved, "An unreadable library is not an empty one")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")

		gateway.fetchPersonsResultToBeReturned = .success([person(born: date(2018, 4, 2, 12))])
		await presenter.load()
		XCTAssertEqual(clock.day, saved, "A read that succeeds keeps the day within the people's range")
		XCTAssertEqual(presenter.timeTravelDock, .capsule)
	}

	func testOverlappingLoadsAtLaunchKeepTheSavedDay() async {
		let saved = CalendarDay(year: 2021, month: 11, day: 5)
		makeClock().set(saved, range: range)
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([person(born: date(2018, 4, 2, 12))])
		let gate = AsyncStream.makeStream(of: Void.self)
		var isReading = false
		gateway.onFetch = {
			isReading = true
			for await _ in gate.stream { break }
		}
		let clock = makeClock()
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, now: { [now] in now }, referenceClock: clock), reloadWidgets: {})
		let launch = Task {
			await presenter.load()
			presenter.normalizeReferenceDay()
			return presenter.persons.count
		}
		await yieldUntil { isReading }
		// The second load joins the first in the same turn of the main actor that signals its start.
		let started = AsyncStream.makeStream(of: Void.self)
		let active = Task {
			started.continuation.yield()
			await presenter.load()
			presenter.normalizeReferenceDay()
			return presenter.persons.count
		}
		for await _ in started.stream { break }
		XCTAssertFalse(presenter.hasLoadedPeople)

		gate.continuation.yield()
		let seen = [await launch.value, await active.value]

		XCTAssertEqual(seen, [1, 1], "Each caller returns once the people are in")
		XCTAssertTrue(presenter.hasLoadedPeople)
		XCTAssertEqual(clock.day, saved, "A read still landing is not an empty library")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")
		XCTAssertEqual(presenter.timeTravelDock, .capsule)
	}
}

extension ReferenceClockTests {
	func testAFlingStillSettlingAfterTodayChangesNothing() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], defaults: defaults)
		presenter.openTimeTravel()
		presenter.selectRulerDay(CalendarDay(year: 2020, month: 5, day: 5))
		presenter.returnToToday()
		XCTAssertEqual(presenter.timeTravelDock, .closed)

		presenter.selectRulerDay(CalendarDay(year: 2020, month: 5, day: 9))

		XCTAssertNil(presenter.referenceClock.day, "The app stays in the present")
		XCTAssertFalse(presenter.referenceClock.isShifted)
		XCTAssertEqual(presenter.timeTravelDock, .closed, "and no shifted day hides behind the closed dock")
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "Nothing is written")
	}

	func testAFlingStillSettlingAfterCollapseKeepsTheDayTheDockFoldedOn() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], defaults: defaults)
		presenter.openTimeTravel()
		presenter.selectRulerDay(CalendarDay(year: 2020, month: 5, day: 5))
		presenter.collapseTimeTravel()
		XCTAssertEqual(presenter.timeTravelDock, .capsule)

		presenter.selectRulerDay(CalendarDay(year: 2020, month: 5, day: 9))

		XCTAssertEqual(presenter.referenceClock.day, CalendarDay(year: 2020, month: 5, day: 5), "The capsule's day stays")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
		XCTAssertEqual(presenter.timeTravelDock, .capsule)
	}

	func testAShiftedDaySetWithTheDockClosedShowsInTheCapsule() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))])
		XCTAssertEqual(presenter.timeTravelDock, .closed)

		presenter.setReferenceDay(CalendarDay(year: 2020, month: 5, day: 5))

		XCTAssertEqual(presenter.timeTravelDock, .capsule, "Another day can never hide")
		presenter.setReferenceDay(nil)
		XCTAssertEqual(presenter.timeTravelDock, .closed, "The present needs no capsule")
	}
}

extension ReferenceClockTests {
	private var range: ClosedRange<CalendarDay> {
		CalendarDay(year: 2018, month: 4, day: 2)...CalendarDay(year: 2029, month: 11, day: 28)
	}

	private func makeClock() -> ReferenceClock {
		ReferenceClock(defaults: defaults, now: { [unowned self] in now }, calendar: calendar)
	}

	private func loadedPresenter(_ people: [Person], defaults: UserDefaults? = nil) async -> PeoplePresenter {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(people)
		let clock = ReferenceClock(defaults: defaults, now: { [now] in now }, calendar: calendar)
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, now: { [now] in now }, referenceClock: clock), reloadWidgets: {})
		await presenter.load()
		return presenter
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

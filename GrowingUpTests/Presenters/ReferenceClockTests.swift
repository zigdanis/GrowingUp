import Core
import XCTest

@testable import GrowingUp

/// The day the app looks at people on: kept between launches in the app's own defaults, within the people's range, and
/// back in the present once a saved day becomes today or a saved future day arrives.
@MainActor
final class ReferenceClockTests: XCTestCase {
	/// The test's own defaults, removed after it.
	private lazy var defaults: UserDefaults = {
		let suite = "ReferenceClockTests.\(UUID().uuidString)"
		addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
		return UserDefaults(suiteName: suite)!
	}()
	/// The real clock: 28 November 2026, 15:00 UTC, until a test moves it.
	private var now = Date(timeIntervalSince1970: 1_795_878_000)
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
		XCTAssertEqual(clock.effectiveDate, now)
	}

	func testAShiftedDaySurvivesARelaunchAndSaysSoOnce() {
		let past = CalendarDay(year: 2021, month: 11, day: 5)
		let clock = makeClock()
		clock.set(past, range: range)
		XCTAssertEqual(clock.day, past)
		XCTAssertFalse(clock.didLaunchShifted, "Moving the ruler is no relaunch")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")
		XCTAssertEqual(clock.effectiveDate, past.endOfDay(in: calendar), "Ages count to the end of the day")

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
		XCTAssertNil(defaults.object(forKey: ReferenceClock.wasFutureKey))
	}

	func testADayIsKeptWithinTheRange() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 1990, month: 1, day: 1), range: range)
		XCTAssertEqual(clock.day, range.lowerBound)
		clock.set(CalendarDay(year: 2040, month: 1, day: 1), range: range)
		XCTAssertEqual(clock.day, range.upperBound)
	}

	func testASavedFutureDayThatArrivedReturnsToThePresent() {
		let future = CalendarDay(year: 2026, month: 12, day: 24)
		let clock = makeClock()
		clock.set(future, range: range)
		XCTAssertTrue(defaults.bool(forKey: ReferenceClock.wasFutureKey))
		now = date(2026, 12, 20, 9)
		clock.normalize(range: range)
		XCTAssertEqual(clock.day, future, "Not there yet")
		now = date(2026, 12, 25, 9)
		XCTAssertFalse(makeClock().isShifted, "A relaunch after the day arrived is live")
		clock.normalize(range: range)
		XCTAssertNil(clock.day)
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey))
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

	func testTheRangeRunsFromTheEldestBirthToThreeYearsAhead() {
		let today = CalendarDay(year: 2026, month: 11, day: 28)
		XCTAssertNil(ReferenceClock.range(for: [], today: today, calendar: calendar))
		let range = ReferenceClock.range(for: [person(born: date(2020, 6, 3, 8)), person(born: date(1958, 2, 1, 12))], today: today, calendar: calendar)
		XCTAssertEqual(range, CalendarDay(year: 1958, month: 2, day: 1)...CalendarDay(year: 2029, month: 11, day: 28))
	}

	func testTestsAndUITestLaunchesNeverKeepADay() {
		let clock = ReferenceClock.ephemeral(now: { [now] in now }, calendar: calendar)
		clock.set(CalendarDay(year: 2022, month: 1, day: 1), range: range)
		XCTAssertNil(UserDefaults.standard.string(forKey: ReferenceClock.dayKey), "Only the live app writes the app's own defaults")
		XCTAssertFalse(ReferenceClock.ephemeral(now: { [now] in now }, calendar: calendar).isShifted)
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
		XCTAssertEqual(presenter.timeTravelDock, .compact, "Another day can never hide")
		presenter.returnToToday()
		XCTAssertEqual(presenter.timeTravelDock, .closed)
		XCTAssertNil(presenter.referenceClock.day)
	}

	func testRemovingTheEldestMovesASavedDayToTheNewStart() async {
		let eldest = person(born: date(2010, 1, 1, 12))
		let younger = person(born: date(2018, 4, 2, 12))
		let presenter = await loadedPresenter([eldest, younger])
		presenter.setReferenceDay(CalendarDay(year: 2012, month: 5, day: 5))
		XCTAssertEqual(presenter.referenceRange?.lowerBound, CalendarDay(year: 2010, month: 1, day: 1))
		presenter.apply(.removed(eldest), from: nil)
		XCTAssertEqual(presenter.referenceClock.day, CalendarDay(year: 2018, month: 4, day: 2))
		XCTAssertEqual(presenter.timeTravelDock, .compact)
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
		// As on every return to the app, which normalizes the day after another read.
		presenter.normalizeReferenceDay()
		presenter.handleDayChange()
		XCTAssertEqual(clock.day, saved, "An unreadable library is not an empty one")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")

		gateway.fetchPersonsResultToBeReturned = .success([person(born: date(2018, 4, 2, 12))])
		await presenter.load()
		XCTAssertEqual(clock.day, saved, "A read that succeeds keeps the day within the people's range")
		XCTAssertEqual(presenter.timeTravelDock, .compact)
	}

	func testOverlappingLoadsAtLaunchKeepTheSavedDay() async {
		let saved = CalendarDay(year: 2021, month: 11, day: 5)
		makeClock().set(saved, range: range)
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([person(born: date(2018, 4, 2, 12))])
		let gate = AsyncStream.makeStream(of: Void.self)
		gateway.onFetch = {
			for await _ in gate.stream { break }
		}
		let clock = makeClock()
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, now: { [now] in now }, referenceClock: clock), reloadWidgets: {})
		// The launch and the scene becoming active both load, then keep the saved day valid.
		let launch = Task {
			await presenter.load()
			presenter.normalizeReferenceDay()
			return presenter.persons.count
		}
		let active = Task {
			await presenter.load()
			presenter.normalizeReferenceDay()
			return presenter.persons.count
		}
		for _ in 0..<10 { await Task.yield() }
		XCTAssertFalse(presenter.hasLoadedPeople)

		gate.continuation.yield()
		let seen = [await launch.value, await active.value]

		XCTAssertEqual(seen, [1, 1], "Each caller returns once the people are in")
		XCTAssertTrue(presenter.hasLoadedPeople)
		XCTAssertEqual(clock.day, saved, "A read still landing is not an empty library")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2021-11-05")
		XCTAssertEqual(presenter.timeTravelDock, .compact)
	}

	func testCollapsingTheRulerMidFlingWritesTheDayItReached() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true, defaults: defaults)
		presenter.openTimeTravel()
		presenter.setReferenceDay(CalendarDay(year: 2020, month: 5, day: 5), persist: false)

		presenter.collapseTimeTravel()

		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
		XCTAssertEqual(presenter.timeTravelDock, .compact)
	}

	func testMidnightWhileTheAppIsOpenMovesTodayAndAnArrivedDayReturnsToThePresent() {
		let tomorrow = CalendarDay(year: 2026, month: 11, day: 29)
		let clock = makeClock()
		clock.set(tomorrow, range: range)
		now = date(2026, 11, 29, 0, 0, 5)
		XCTAssertEqual(clock.today, CalendarDay(year: 2026, month: 11, day: 28), "Today is read again only when told to")
		clock.refreshToday()
		XCTAssertEqual(clock.today, tomorrow)
		XCTAssertEqual(clock.day, tomorrow, "Refreshing today alone moves no day")
		clock.normalize(range: range)
		XCTAssertNil(clock.day, "The saved future day has arrived")
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey))
	}

	func testADayChangeWhileTheAppIsOpenFoldsTheCapsuleAway() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true)
		presenter.setReferenceDay(CalendarDay(year: 2026, month: 11, day: 29))
		presenter.collapseTimeTravel()
		presenter.normalizeReferenceDay()
		XCTAssertEqual(presenter.timeTravelDock, .compact)
		now = date(2026, 11, 29, 0, 0, 5)
		presenter.handleDayChange()
		XCTAssertNil(presenter.referenceClock.day)
		XCTAssertEqual(presenter.referenceClock.today, CalendarDay(year: 2026, month: 11, day: 29))
		XCTAssertEqual(presenter.timeTravelDock, .closed)
	}

	func testADragWritesItsDayOnlyOnceItSettles() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 2022, month: 3, day: 1), range: range, persist: false)
		clock.set(CalendarDay(year: 2022, month: 3, day: 2), range: range, persist: false)
		XCTAssertEqual(clock.day, CalendarDay(year: 2022, month: 3, day: 2), "The day moves at once")
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "but is not written on every frame")
		clock.flushPersistence()
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2022-03-02")
		XCTAssertFalse(defaults.bool(forKey: ReferenceClock.wasFutureKey))

		clock.set(CalendarDay(year: 2027, month: 1, day: 1), range: range, persist: false)
		clock.resetToToday()
		clock.flushPersistence()
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "Returning to today forgets a day never written")

		clock.set(CalendarDay(year: 2027, month: 1, day: 1), range: range)
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2027-01-01", "A tap writes at once")
		XCTAssertTrue(defaults.bool(forKey: ReferenceClock.wasFutureKey))
	}

	func testADragPassingThroughTodayKeepsTheSavedDayUntilItSettles() {
		let clock = makeClock()
		clock.set(CalendarDay(year: 2022, month: 3, day: 1), range: range)
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2022-03-01")

		clock.set(CalendarDay(year: 2026, month: 11, day: 28), range: range, persist: false)
		XCTAssertNil(clock.day, "The app shows the present at once")
		XCTAssertFalse(clock.isShifted)
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2022-03-01", "but the saved day stays until the drag settles")
		clock.set(nil, range: range, persist: false)
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2022-03-01", "No day at all waits for the rest too")

		clock.flushPersistence()
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "A drag that came to rest on today forgets the saved day")
		XCTAssertNil(defaults.object(forKey: ReferenceClock.wasFutureKey))

		clock.set(CalendarDay(year: 2027, month: 1, day: 1), range: range)
		clock.set(CalendarDay(year: 2026, month: 11, day: 28), range: range, persist: false)
		clock.set(CalendarDay(year: 2026, month: 12, day: 1), range: range, persist: false)
		clock.flushPersistence()
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2026-12-01", "A drag only passing through today writes where it rests")
		XCTAssertTrue(defaults.bool(forKey: ReferenceClock.wasFutureKey))

		clock.set(CalendarDay(year: 2026, month: 11, day: 28), range: range)
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "A tap on today forgets the saved day at once")
	}

	func testThePresenterWritesADraggedDayWhenItSettles() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true, defaults: defaults)
		presenter.setReferenceDay(CalendarDay(year: 2020, month: 5, day: 5), persist: false)
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey))
		presenter.settleReferenceDay()
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
	}

}

/// A fling still decelerating once "Today", "Collapse" or the calendar took over moves and writes no day.
extension ReferenceClockTests {
	// MARK: - A fling outliving the open dock

	func testTheOpenRulersScrubsMoveTheDayAndWriteItOnceSettled() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true, defaults: defaults)
		presenter.openTimeTravel()
		presenter.scrubReferenceDay(CalendarDay(year: 2020, month: 5, day: 5))
		XCTAssertEqual(presenter.referenceClock.day, CalendarDay(year: 2020, month: 5, day: 5))
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "Not on every frame")
		presenter.settleScrubbedReferenceDay()
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
	}

	func testAFlingStillSettlingAfterTodayChangesNothing() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true, defaults: defaults)
		presenter.openTimeTravel()
		presenter.scrubReferenceDay(CalendarDay(year: 2020, month: 5, day: 5))
		presenter.returnToToday()
		XCTAssertEqual(presenter.timeTravelDock, .closed)

		// The fling's last frames, and its rest, arrive after "Today".
		presenter.scrubReferenceDay(CalendarDay(year: 2020, month: 5, day: 9))
		presenter.settleScrubbedReferenceDay()

		XCTAssertNil(presenter.referenceClock.day, "The app stays in the present")
		XCTAssertFalse(presenter.referenceClock.isShifted)
		XCTAssertEqual(presenter.timeTravelDock, .closed, "and no shifted day hides behind the closed dock")
		XCTAssertNil(defaults.string(forKey: ReferenceClock.dayKey), "Nothing is written")
	}

	func testAFlingStillSettlingAfterCollapseKeepsTheDayTheDockFoldedOn() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))], movingClock: true, defaults: defaults)
		presenter.openTimeTravel()
		presenter.scrubReferenceDay(CalendarDay(year: 2020, month: 5, day: 5))
		presenter.collapseTimeTravel()
		XCTAssertEqual(presenter.timeTravelDock, .compact)

		presenter.scrubReferenceDay(CalendarDay(year: 2020, month: 5, day: 9))
		presenter.settleScrubbedReferenceDay()

		XCTAssertEqual(presenter.referenceClock.day, CalendarDay(year: 2020, month: 5, day: 5), "The capsule's day stays")
		XCTAssertEqual(defaults.string(forKey: ReferenceClock.dayKey), "2020-05-05")
		XCTAssertEqual(presenter.timeTravelDock, .compact)
	}

	func testAShiftedDaySetWithTheDockClosedShowsInTheCapsule() async {
		let presenter = await loadedPresenter([person(born: date(2018, 4, 2, 12))])
		XCTAssertEqual(presenter.timeTravelDock, .closed)

		presenter.setReferenceDay(CalendarDay(year: 2020, month: 5, day: 5))

		XCTAssertEqual(presenter.timeTravelDock, .compact, "Another day can never hide")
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

	/// A presenter with `people` read; with `movingClock`, its clock follows the test's `now` as the test moves it, and with
	/// `defaults` it keeps its day there.
	private func loadedPresenter(_ people: [Person], movingClock: Bool = false, defaults: UserDefaults? = nil) async -> PeoplePresenter {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(people)
		let fixed = now
		let clockNow: () -> Date = movingClock ? { [unowned self] in now } : { fixed }
		let clock =
			defaults.map { ReferenceClock(defaults: $0, now: clockNow, calendar: calendar) }
			?? ReferenceClock.ephemeral(now: clockNow, calendar: calendar)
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

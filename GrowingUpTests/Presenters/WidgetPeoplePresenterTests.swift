import Core
import XCTest

@testable import GrowingUp

@MainActor
final class WidgetPeoplePresenterTests: XCTestCase {
	private let addLink = URL(string: "growingup-app://\(Constants.widgetAddPersonHost)")!

	func testAnEmptyLibraryOpensANewPerson() async {
		let analytics = AnalyticsGatewaySpy()
		let (presenter, _) = await loadedPresenter([], analytics: analytics)
		presenter.open(addLink)
		XCTAssertTrue(presenter.editMode?.isNewPerson == true)
		XCTAssertNil(presenter.widgetPeople)
		XCTAssertEqual(
			analytics.events, [.widgetLinkOpened(target: .addPerson), .personEditorOpened(isNewPerson: true, source: .widget)])
	}

	func testALibraryWithPeopleOpensTheSheetAndNoEditor() async {
		let people = makePeople(count: 3)
		let analytics = AnalyticsGatewaySpy()
		let (presenter, _) = await loadedPresenter(people, analytics: analytics)
		presenter.open(addLink)
		XCTAssertNil(presenter.editor)
		XCTAssertFalse(presenter.isViewing)
		let sheet = presenter.widgetPeople
		sheet?.appear()
		XCTAssertEqual(sheet?.source, .widget)
		XCTAssertEqual(sheet?.persons.map(\.id), people.map(\.id), "Everyone, in mosaic order")
		XCTAssertEqual(
			analytics.events,
			[.widgetLinkOpened(target: .choosePeople), .widgetPeopleOpened(source: .widget, peopleCount: 3, pinnedCount: 0)])
		presenter.open(addLink)
		XCTAssertTrue(presenter.widgetPeople === sheet, "A second link keeps the open sheet")
	}

	func testALinkBeforeTheLoadWaitsForThePeople() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(makePeople(count: 2))
		let analytics = AnalyticsGatewaySpy()
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, analytics: analytics), reloadWidgets: {})
		presenter.open(addLink)
		XCTAssertNil(presenter.widgetPeople)
		XCTAssertEqual(analytics.events, [], "Which way the link goes is known only once the people load")
		await presenter.load()
		XCTAssertEqual(presenter.widgetPeople?.source, .widget)
		XCTAssertNil(presenter.editor)
	}

	func testAFailedLoadOpensNothing() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .failure(.coreDataFetchFailed)
		let analytics = AnalyticsGatewaySpy()
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway, analytics: analytics), reloadWidgets: {})
		presenter.open(addLink)
		await presenter.load()
		XCTAssertNil(presenter.widgetPeople)
		XCTAssertNil(presenter.editor)
		presenter.openWidgetPeople(from: .settings)
		XCTAssertNil(presenter.widgetPeople, "Nobody to choose from while the people are unavailable")
		XCTAssertFalse(analytics.events.contains { $0.name == "widget_link_opened" })
	}

	func testASwitchSavesAtOnceAndTheMosaicAndWidgetsFollow() async throws {
		let people = makePeople(count: 2)
		var reloads = 0
		let analytics = AnalyticsGatewaySpy()
		let (presenter, gateway) = await loadedPresenter(people, analytics: analytics, reloadWidgets: { reloads += 1 })
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		await sheet.setOnWidget(true, for: people[1])
		XCTAssertEqual(gateway.widgetMembershipChanges.map(\.personID), [people[1].id])
		XCTAssertEqual(gateway.widgetMembershipChanges.map(\.isOnWidget), [true])
		XCTAssertEqual(presenter.persons.map(\.isOnWidget), [false, true])
		XCTAssertTrue(sheet.isOnWidget(people[1]))
		XCTAssertEqual(sheet.pinnedCount, 1)
		XCTAssertEqual(reloads, 1)
		XCTAssertEqual(analytics.contexts.last, AnalyticsContext(peopleCount: 2, widgetPeopleCount: 1))
		XCTAssertFalse(gateway.editPersonCalled, "Only the membership is stored, not the whole person")
		await sheet.setOnWidget(true, for: presenter.persons[1])
		XCTAssertEqual(gateway.widgetMembershipChanges.count, 1, "A switch already on stores nothing")
	}

	func testAnEditorSaveThatEndsAfterAPinKeepsThePin() async throws {
		let people = makePeople(count: 2)
		let (presenter, _) = await loadedPresenter(people, analytics: AnalyticsGatewaySpy())
		presenter.edit(people[0])
		let editor = presenter.editor
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		await sheet.setOnWidget(true, for: people[0])
		var renamed = people[0]
		renamed.name = "Renamed"
		presenter.apply(.saved(renamed), from: editor)
		XCTAssertEqual(presenter.persons[0].name, "Renamed")
		XCTAssertTrue(presenter.persons[0].isOnWidget, "The editor's switch was untouched, so the sheet's pin stays")
	}

	func testAnEditorSaveThatReturnsAnOlderPinKeepsTheSheetsLaterUnpin() async throws {
		let people = makePeople(count: 2)
		let (presenter, _) = await loadedPresenter(people, analytics: AnalyticsGatewaySpy())
		presenter.edit(people[0])
		let editor = presenter.editor
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		await sheet.setOnWidget(true, for: people[0])
		var saved = people[0]
		saved.isOnWidget = true
		await sheet.setOnWidget(false, for: people[0])
		presenter.apply(.saved(saved), from: editor)
		XCTAssertFalse(presenter.persons[0].isOnWidget, "The save read the pin before the sheet took it back")
	}

	func testAFailedSaveShowsAnAlertAndTheSwitchReturns() async throws {
		let people = makePeople(count: 2)
		var reloads = 0
		let analytics = AnalyticsGatewaySpy()
		let (presenter, gateway) = await loadedPresenter(people, analytics: analytics, reloadWidgets: { reloads += 1 })
		gateway.setOnWidgetError = .coreDataSaveFailed
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		await sheet.setOnWidget(true, for: people[0])
		XCTAssertNotNil(sheet.error)
		XCTAssertFalse(sheet.isOnWidget(people[0]))
		XCTAssertEqual(presenter.persons.map(\.isOnWidget), [false, false])
		XCTAssertEqual(reloads, 0)
		XCTAssertEqual(analytics.operations, ["pin_person"])
	}

	func testSixOnDisablesTheRestAndTurningOneOffMakesRoom() async throws {
		let people = makePeople(count: Constants.widgetPeopleLimit + 1, pinned: Constants.widgetPeopleLimit)
		let (presenter, gateway) = await loadedPresenter(people, analytics: AnalyticsGatewaySpy())
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		let seventh = people[Constants.widgetPeopleLimit]
		XCTAssertTrue(sheet.isFull)
		XCTAssertTrue(sheet.isLockedOut(seventh))
		XCTAssertFalse(sheet.isLockedOut(people[0]), "Someone on the widgets can always be turned off")
		await sheet.setOnWidget(true, for: seventh)
		XCTAssertTrue(gateway.widgetMembershipChanges.isEmpty, "A seventh is refused before the store")
		await sheet.setOnWidget(false, for: people[0])
		XCTAssertFalse(sheet.isFull)
		XCTAssertFalse(sheet.isLockedOut(seventh))
		await sheet.setOnWidget(true, for: seventh)
		XCTAssertEqual(presenter.persons.filter(\.isOnWidget).count, Constants.widgetPeopleLimit)
		XCTAssertTrue(sheet.isOnWidget(presenter.persons[Constants.widgetPeopleLimit]))
	}

	func testTheStoresLimitIsExplainedButNotReported() async throws {
		let people = makePeople(count: 2)
		let analytics = AnalyticsGatewaySpy()
		let (presenter, gateway) = await loadedPresenter(people, analytics: analytics)
		gateway.setOnWidgetError = .widgetPeopleLimitReached
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		await sheet.setOnWidget(true, for: people[0])
		XCTAssertEqual(sheet.error?.message, SceneError(CoreError.widgetPeopleLimitReached).message)
		XCTAssertEqual(analytics.operations, [])
	}

	func testClosingTracksHowManyWereOnTheWidgetsBeforeAndAfter() async throws {
		let people = makePeople(count: 3, pinned: 1)
		let analytics = AnalyticsGatewaySpy()
		let (presenter, _) = await loadedPresenter(people, analytics: analytics)
		presenter.openWidgetPeople(from: .settings)
		let sheet = try XCTUnwrap(presenter.widgetPeople)
		XCTAssertTrue(analytics.events.isEmpty, "Nothing is tracked until the sheet shows")
		sheet.appear()
		sheet.appear()
		await sheet.setOnWidget(true, for: people[1])
		await sheet.setOnWidget(true, for: people[2])
		presenter.closeWidgetPeople()
		XCTAssertNil(presenter.widgetPeople)
		XCTAssertEqual(
			analytics.events,
			[
				.widgetPeopleOpened(source: .settings, peopleCount: 3, pinnedCount: 1),
				.widgetPeopleClosed(source: .settings, pinnedBefore: 1, pinnedAfter: 3)
			])
		presenter.closeWidgetPeople()
		XCTAssertEqual(analytics.events.count, 2, "A closed sheet closes once")
	}

	func testASheetClosedBeforeItShowedTracksNothing() async {
		let analytics = AnalyticsGatewaySpy()
		let (presenter, _) = await loadedPresenter(makePeople(count: 2), analytics: analytics)
		presenter.openWidgetPeople(from: .settings)
		presenter.closeWidgetPeople()
		XCTAssertTrue(analytics.events.isEmpty)
	}

	private func loadedPresenter(
		_ people: [Person], analytics: AnalyticsGatewaySpy, reloadWidgets: @escaping () -> Void = {}
	) async -> (PeoplePresenter, PersonsGatewaySpy) {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(people)
		let presenter = PeoplePresenter(
			configurator: SceneConfigurator(gateway: gateway, analytics: analytics), reloadWidgets: reloadWidgets)
		await presenter.load()
		return (presenter, gateway)
	}

	private func makePeople(count: Int, pinned: Int = 0) -> [Person] {
		(0..<count).map { index in
			var person = Person.createPerson()
			person.name = "Person \(index)"
			person.displayOrder = index + 1
			person.isOnWidget = index < pinned
			return person
		}
	}
}

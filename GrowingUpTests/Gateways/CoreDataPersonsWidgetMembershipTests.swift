import XCTest

@testable import Core
@testable import GrowingUp

final class CoreDataPersonsWidgetMembershipTests: XCTestCase {
	private let gateway = CoreDataPersonsGateway(coreDataStack: InMemoryCoreDataStack())

	func testChangesOnlyTheMembership() async throws {
		var parameters = AddPersonParameters.createParameters()
		parameters.isOnWidget = false
		let added = try await gateway.add(parameters: parameters)

		let pinned = try await gateway.setOnWidget(true, personID: added.id)
		var expected = added
		expected.isOnWidget = true
		XCTAssertEqual(pinned, expected)
		let widgetPeople = try await gateway.fetchWidgetPersons()
		XCTAssertEqual(widgetPeople.map(\.id), [added.id])

		let unpinned = try await gateway.setOnWidget(false, personID: added.id)
		XCTAssertEqual(unpinned, added)
		let widgetPeopleAfterUnpin = try await gateway.fetchWidgetPersons()
		let people = try await gateway.fetchPersons()
		XCTAssertEqual(widgetPeopleAfterUnpin, [])
		XCTAssertEqual(people, [added])
	}

	func testAnEditorSaveKeepsAPinMadeWhileItWasOpen() async throws {
		var parameters = AddPersonParameters.createParameters()
		parameters.isOnWidget = false
		let opened = try await gateway.add(parameters: parameters)
		_ = try await gateway.setOnWidget(true, personID: opened.id)

		parameters.name = "Renamed"
		let saved = try await gateway.edit(person: opened, with: parameters)

		XCTAssertTrue(saved.isOnWidget, "The editor left its switch alone, so the sheet's pin stays")
		XCTAssertEqual(saved.name, "Renamed")
		let unpinned = try await gateway.edit(person: saved, with: parameters)
		XCTAssertFalse(unpinned.isOnWidget, "Turning the editor's switch off still takes the person off")
	}

	func testAnEditorCannotPinASeventhThatTheSheetFilledMeanwhile() async throws {
		var parameters = AddPersonParameters.createParameters()
		parameters.isOnWidget = false
		let opened = try await gateway.add(parameters: parameters)
		for _ in 0..<6 {
			_ = try await gateway.add(parameters: .createParameters())
		}
		parameters.isOnWidget = true
		do {
			_ = try await gateway.edit(person: opened, with: parameters)
			XCTFail("A seventh must be refused")
		} catch let error as CoreError {
			XCTAssertEqual(error, .widgetPeopleLimitReached)
		}
		let pinned = try await gateway.fetchWidgetPersons()
		XCTAssertEqual(pinned.count, 6)
	}

	func testRefusesASeventhUntilSomeoneIsTakenOff() async throws {
		for _ in 0..<6 {
			_ = try await gateway.add(parameters: .createParameters())
		}
		var parameters = AddPersonParameters.createParameters()
		parameters.isOnWidget = false
		let seventh = try await gateway.add(parameters: parameters)
		let pinnedPeople = try await gateway.fetchWidgetPersons()

		do {
			_ = try await gateway.setOnWidget(true, personID: seventh.id)
			XCTFail("A seventh person must not be pinned")
		} catch {
			XCTAssertEqual(error as? CoreError, .widgetPeopleLimitReached)
		}
		let pinnedAfterFailure = try await gateway.fetchWidgetPersons()
		XCTAssertEqual(pinnedAfterFailure, pinnedPeople)
		let pinnedAgain = try await gateway.setOnWidget(true, personID: XCTUnwrap(pinnedPeople.first).id)
		XCTAssertTrue(pinnedAgain.isOnWidget, "Someone already on the widgets stays there with six on")

		_ = try await gateway.setOnWidget(false, personID: XCTUnwrap(pinnedPeople.first).id)
		let replacement = try await gateway.setOnWidget(true, personID: seventh.id)
		XCTAssertTrue(replacement.isOnWidget)
		let finalPinned = try await gateway.fetchWidgetPersons()
		XCTAssertEqual(finalPinned.count, 6)
		XCTAssertTrue(finalPinned.contains { $0.id == seventh.id })
	}

	func testAMissingPersonFails() async throws {
		do {
			_ = try await gateway.setOnWidget(true, personID: UUID())
			XCTFail("Nobody to pin")
		} catch {
			XCTAssertEqual(error as? CoreError, .coreDataFetchFailed)
		}
	}
}

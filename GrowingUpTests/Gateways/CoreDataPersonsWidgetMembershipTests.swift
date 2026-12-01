import XCTest

@testable import Core
@testable import GrowingUp

/// The "On widget" sheet's switches store one person's widget membership, held to six pinned people like every other way
/// of pinning someone.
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

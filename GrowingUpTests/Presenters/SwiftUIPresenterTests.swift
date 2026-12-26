import Core
import XCTest

@testable import GrowingUp

@MainActor
final class SwiftUIPresenterTests: XCTestCase {
	func testColdWidgetLinkWaitsForLoadAndUsesSixthPinnedCreationOrder() async {
		let gateway = PersonsGatewaySpy()
		let pinned = pinnedPeople(count: Constants.widgetPeopleLimit)
		var unpinned = Person.createPerson()
		unpinned.createdDate = Date(timeIntervalSince1970: -1)
		unpinned.isOnWidget = false
		gateway.fetchPersonsResultToBeReturned = .success([unpinned] + pinned.reversed())
		let presenter = PeoplePresenter(configurator: SceneConfigurator(gateway: gateway), reloadWidgets: {})
		presenter.open(WidgetLink.personIndex(5).url)
		await presenter.load()
		XCTAssertEqual(presenter.selectedID, pinned[5].id)
		XCTAssertTrue(presenter.isViewing, "A widget link opens the person over the mosaic")
		presenter.open(URL(string: "growingup-app://?personIndex=-1")!)
		XCTAssertEqual(presenter.selectedID, pinned[5].id)
	}

	func testSaveFailureRestoresButtonsAndDoesNotDismiss() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		gateway.addPersonResultToBeReturned = .failure(.coreDataSaveFailed)
		var mutations = 0
		let presenter = SceneConfigurator(gateway: gateway).editor(person: nil, onMutation: { _ in mutations += 1 })
		await presenter.load()
		presenter.name = "Ada"
		gateway.onAdd = { XCTAssertTrue(presenter.isBusy) }
		await presenter.save()
		XCTAssertFalse(presenter.isBusy)
		XCTAssertEqual(presenter.error?.message, CoreError.coreDataSaveFailed.message)
		XCTAssertEqual(mutations, 0)
	}

	func testDeleteFailureRestoresButtonsAndPreservesPerson() async {
		let gateway = PersonsGatewaySpy()
		gateway.removePersonResultToBeReturned = .failure(.coreDataSaveFailed)
		let person = Person.createPerson()
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in XCTFail("Must not dismiss") })
		await presenter.load()
		gateway.onRemove = { XCTAssertTrue(presenter.isBusy) }
		await presenter.remove()
		XCTAssertFalse(presenter.isBusy)
		XCTAssertNotNil(presenter.error)
		XCTAssertEqual(presenter.person, person)
	}

	func testBlankNameDoesNotCallPersistence() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let presenter = SceneConfigurator(gateway: gateway).editor(person: nil, onMutation: { _ in })
		await presenter.load()
		presenter.name = "  "
		// Spaces alone are no change, so another field makes the draft worth saving.
		presenter.celebratesBirthdays = false
		XCTAssertFalse(presenter.canSave)
		await presenter.save()
		XCTAssertFalse(gateway.addPersonCalled)
		XCTAssertEqual(presenter.error?.message, CoreError.noNameValue.message)
	}

	func testBirthdayFieldsPreserveTheOtherComponentAndSaveCombinedDate() async {
		let gateway = PersonsGatewaySpy()
		var person = Person.createPerson()
		let calendar = Calendar.current
		person.birthday = calendar.date(from: DateComponents(year: 2020, month: 1, day: 2, hour: 15, minute: 8))!
		gateway.editPersonResultToBeReturned = .success(person)
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in })
		await presenter.load()
		presenter.dayOfBirth = calendar.date(from: DateComponents(year: 2021, month: 3, day: 4))!
		XCTAssertEqual(calendar.component(.hour, from: presenter.birthday), 15)
		XCTAssertEqual(calendar.component(.minute, from: presenter.birthday), 8)
		presenter.timeOfBirth = calendar.date(from: DateComponents(year: 2024, month: 5, day: 6, hour: 9, minute: 30))!
		let expected = calendar.date(from: DateComponents(year: 2021, month: 3, day: 4, hour: 9, minute: 30))!
		XCTAssertEqual(presenter.birthday, expected)
		presenter.isOnWidget = false
		await presenter.save()
		XCTAssertEqual(gateway.addPersonParameters.dayOfBirth, expected)
		XCTAssertEqual(gateway.addPersonParameters.timeOfBirth, expected)
	}

	func testBirthdayFieldsClampFutureDateAndTime() {
		let gateway = PersonsGatewaySpy()
		let calendar = Calendar.current
		let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 5, hour: 12, minute: 0))!
		let presenter = SceneConfigurator(gateway: gateway, now: { now }).editor(person: nil, onMutation: { _ in })
		presenter.timeOfBirth = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1, hour: 18, minute: 30))!
		XCTAssertEqual(presenter.birthday, now)
		presenter.dayOfBirth = now.addingTimeInterval(86_400)
		XCTAssertEqual(presenter.birthday, now)
		presenter.dayOfBirth = now.addingTimeInterval(-86_400)
		presenter.timeOfBirth = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1, hour: 18, minute: 30))!
		XCTAssertEqual(presenter.birthday, calendar.date(from: DateComponents(year: 2026, month: 10, day: 4, hour: 18, minute: 30))!)
	}

	func testAPersonWithoutPicturesShowsTheMonogram() async {
		var person = Person.createPerson()
		person.appPicId = nil
		person.widgetPicId = nil
		let presenter = OverviewPresenter(loadImage: { _ in
			XCTFail("No image to load"); return UIImage()
		})
		await presenter.load(person: person)
		XCTAssertNil(presenter.image)
		XCTAssertTrue(presenter.showsMonogram)
	}

	func testTheSixthPinSaves() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(pinnedPeople(count: Constants.widgetPeopleLimit - 1))
		gateway.addPersonResultToBeReturned = .success(.createPerson())
		var saved = false
		let presenter = SceneConfigurator(gateway: gateway).editor(person: nil, onMutation: { _ in saved = true })
		await presenter.load()
		XCTAssertTrue(presenter.isOnWidget)
		presenter.name = "Sixth"
		await presenter.save()
		XCTAssertTrue(saved)
		XCTAssertTrue(gateway.addPersonCalled)
		XCTAssertTrue(gateway.addPersonParameters.isOnWidget)
		XCTAssertNil(presenter.error)
	}

	func testSeventhPinIsRejectedBeforeSavingAndRestoresActions() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(pinnedPeople(count: Constants.widgetPeopleLimit))
		let presenter = SceneConfigurator(gateway: gateway).editor(person: nil, onMutation: { _ in XCTFail("Pin limit") })
		await presenter.load()
		XCTAssertFalse(presenter.isOnWidget)
		presenter.name = "Seventh"
		presenter.isOnWidget = true
		await presenter.save()
		XCTAssertFalse(gateway.addPersonCalled)
		XCTAssertFalse(presenter.isBusy)
		XCTAssertEqual(presenter.error?.message, CoreError.widgetPeopleLimitReached.message)
	}

	func testExistingPinnedPersonCanBeEditedAtPinLimit() async {
		let gateway = PersonsGatewaySpy()
		var person = Person.createPerson()
		person.isOnWidget = true
		gateway.fetchPersonsResultToBeReturned = .success([person] + pinnedPeople(count: Constants.widgetPeopleLimit - 1))
		gateway.editPersonResultToBeReturned = .success(person)
		var saved = false
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in saved = true })
		await presenter.load()
		presenter.name += " Updated"
		await presenter.save()
		XCTAssertTrue(saved)
		XCTAssertTrue(gateway.editPersonCalled)
		XCTAssertNil(presenter.error)
	}

	func testExistingUnpinnedPersonCannotBecomeSeventhPin() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success(pinnedPeople(count: Constants.widgetPeopleLimit))
		let presenter = SceneConfigurator(gateway: gateway).editor(person: .createPerson(), onMutation: { _ in XCTFail("Pin limit") })
		await presenter.load()
		presenter.isOnWidget = true
		await presenter.save()
		XCTAssertFalse(gateway.editPersonCalled)
		XCTAssertFalse(presenter.isBusy)
		XCTAssertNotNil(presenter.error)
	}

	func testUnpinDoesNotRequireCapacityFetch() async {
		let gateway = PersonsGatewaySpy()
		var person = Person.createPerson()
		person.isOnWidget = true
		gateway.editPersonResultToBeReturned = .success(person)
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in })
		await presenter.load()
		presenter.isOnWidget = false
		await presenter.save()
		XCTAssertTrue(gateway.editPersonCalled)
		XCTAssertFalse(gateway.addPersonParameters.isOnWidget)
		XCTAssertNil(presenter.error)
	}

	private func pinnedPeople(count: Int) -> [Person] {
		(0..<count).map { index in
			var person = Person.createPerson()
			person.isOnWidget = true
			person.createdDate = Date(timeIntervalSince1970: Double(index))
			return person
		}
	}

	func testCancellationRestoresActionsWithoutErrorOrMutation() async {
		let gateway = CancelledSaveGateway()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let presenter = SceneConfigurator(gateway: gateway).editor(person: nil, onMutation: { _ in XCTFail("Cancelled") })
		await presenter.load()
		presenter.name = "Ada"
		await presenter.save()
		XCTAssertFalse(presenter.isBusy)
		XCTAssertNil(presenter.error)
	}

}

extension SwiftUIPresenterTests {
	func testExistingEditorTracksEveryFieldAndRevertedDraft() async {
		let gateway = PersonsGatewaySpy()
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2020, month: 1, day: 2, hour: 15, minute: 8))!
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in XCTFail("Unsaved") })
		await presenter.load()
		XCTAssertFalse(presenter.canSave)
		await presenter.save()
		XCTAssertFalse(gateway.editPersonCalled)
		presenter.name += " draft"
		XCTAssertTrue(presenter.canSave)
		presenter.name = person.name
		XCTAssertFalse(presenter.isDirty)
		presenter.timeOfBirth = person.birthday.addingTimeInterval(60)
		XCTAssertTrue(presenter.canSave)
		presenter.timeOfBirth = person.birthday
		XCTAssertFalse(presenter.isDirty)
		presenter.isOnWidget.toggle()
		XCTAssertTrue(presenter.canSave)
		presenter.isOnWidget = person.isOnWidget
		XCTAssertFalse(presenter.isDirty)
		presenter.celebratesBirthdays.toggle()
		XCTAssertTrue(presenter.canSave)
		presenter.celebratesBirthdays = person.celebratesBirthdays
		XCTAssertFalse(presenter.isDirty)
		presenter.widgetDraft.frame(FramedPhoto(source: UIImage(), crop: .whole, picture: UIImage()), from: presenter.primaryPhotoID)
		XCTAssertTrue(presenter.canSave)
		presenter.widgetDraft = WidgetPictureDraft(person: person)
		XCTAssertFalse(presenter.isDirty)
	}

}

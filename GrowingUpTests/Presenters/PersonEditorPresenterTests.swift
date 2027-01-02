import Core
import XCTest

@testable import GrowingUp

@MainActor
final class PersonEditorPresenterTests: XCTestCase {
	private let calendar = Calendar.current

	func testNewPersonBaselineIsCleanUntilANameIsEntered() async {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let now = date(year: 2026, month: 10, day: 5, hour: 12, minute: 34)
		let presenter = SceneConfigurator(gateway: gateway, now: { now }).editor(person: nil, onMutation: { _ in })
		XCTAssertFalse(presenter.isDirty)
		await presenter.load()
		XCTAssertTrue(presenter.isOnWidget)
		XCTAssertTrue(presenter.celebratesBirthdays)
		XCTAssertEqual(presenter.birthday, calendar.startOfDay(for: now))
		XCTAssertNil(presenter.appImage)
		XCTAssertNil(presenter.widgetImage)
		XCTAssertFalse(presenter.isDirty)
		XCTAssertFalse(presenter.canSave)
		presenter.name = "Ada"
		XCTAssertTrue(presenter.canSave)
		presenter.name = "   "
		XCTAssertFalse(presenter.isDirty, "Spaces alone are no name")
		XCTAssertFalse(presenter.canSave)
		presenter.name = ""
		XCTAssertFalse(presenter.isDirty)
	}

	func testTheNameIsSavedWithoutTheSpacesAroundIt() async {
		let gateway = PersonsGatewaySpy()
		var person = Person.createPerson()
		person.name = "Ada"
		gateway.editPersonResultToBeReturned = .success(person)
		let presenter = SceneConfigurator(gateway: gateway).editor(person: person, onMutation: { _ in })
		await presenter.load()
		presenter.name = "  Ada \n"
		XCTAssertFalse(presenter.isDirty, "Spaces around the same name are no change")
		XCTAssertFalse(presenter.canSave)
		presenter.name = "  Ada Lovelace \n"
		XCTAssertTrue(presenter.canSave)
		await presenter.save()
		XCTAssertEqual(gateway.addPersonParameters.name, "Ada Lovelace")
	}

	func testExistingPersonBaselineTracksTheCelebrationChoice() async {
		var person = Person.createPerson()
		person.celebratesBirthdays = false
		let presenter = SceneConfigurator(gateway: PersonsGatewaySpy()).editor(person: person, onMutation: { _ in })
		await presenter.load()
		XCTAssertFalse(presenter.celebratesBirthdays)
		XCTAssertFalse(presenter.isDirty)
		presenter.celebratesBirthdays = true
		XCTAssertTrue(presenter.canSave)
		presenter.celebratesBirthdays = false
		XCTAssertFalse(presenter.isDirty)
	}

	func testPickingThenRemovingANewPhotoRestoresTheCleanDraft() async {
		var person = Person.createPerson()
		person.appPicId = nil
		person.widgetPicId = nil
		person.photos = []
		let presenter = SceneConfigurator(gateway: PersonsGatewaySpy()).editor(person: person, onMutation: { _ in XCTFail("Unsaved") })
		await presenter.load()
		presenter.addPhoto(.whole(image()), from: .photos)
		XCTAssertTrue(presenter.canSave)
		presenter.removeMainPhoto()
		XCTAssertFalse(presenter.isDirty)
		XCTAssertFalse(presenter.canSave)
		XCTAssertNil(presenter.appImage)
		XCTAssertNil(presenter.widgetPicture)
	}

	func testReframingReplacesOnlyTheWidgetPicture() async {
		let person = Person.createPerson()
		let presenter = SceneConfigurator(gateway: PersonsGatewaySpy()).editor(person: person, onMutation: { _ in })
		await presenter.load()
		let reframed = image()
		let crop = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.5, height: 0.375)
		presenter.setWidgetPhoto(FramedPhoto(source: image(), crop: crop, picture: reframed))
		XCTAssertEqual(presenter.appImage?.id, person.appPicId)
		XCTAssertNotEqual(presenter.widgetImage?.id, person.widgetPicId)
		XCTAssertTrue(presenter.widgetImage?.uiImage === reframed)
		XCTAssertEqual(presenter.widgetImage?.crop, crop)
		XCTAssertEqual(
			presenter.originalImage?.id, person.appPicId, "A main picture saved before originals were kept now serves as the original")
		XCTAssertEqual(presenter.selectedPhoto?.savedCrop, .whole, "showing all of itself")
		XCTAssertTrue(presenter.canSave)
	}

	func testMissingWidgetPictureIsNotCreatedUntilThePhotoChanges() async {
		var person = Person.createPerson()
		person.widgetPicId = nil
		let presenter = SceneConfigurator(gateway: PersonsGatewaySpy()).editor(person: person, onMutation: { _ in })
		await presenter.load()
		XCTAssertEqual(presenter.appImage?.id, person.appPicId)
		XCTAssertNil(presenter.widgetImage)
		XCTAssertFalse(presenter.isDirty)
	}

	func testThePhotoForFramingPrefersThePickedOriginalAndReportsLoadFailures() async {
		let stored = image()
		var loads: [UUID] = []
		let loader = SceneConfigurator(
			gateway: PersonsGatewaySpy(),
			loadOriginal: { image in
				loads.append(image.id)
				return stored
			})
		let person = Person.createPerson()
		let presenter = loader.editor(person: person, onMutation: { _ in })
		let loaded = await presenter.loadFramingSource()
		XCTAssertTrue(loaded === stored)
		XCTAssertEqual(loads, [person.appPicId].compactMap { $0 }, "A photo picked before originals were kept frames from its main picture")
		let picked = image()
		presenter.addPhoto(FramedPhoto(source: picked, crop: .whole, picture: image()), from: .photos)
		let reused = await presenter.loadFramingSource()
		XCTAssertTrue(reused === picked, "A new photo frames from its whole original, not the main picture")
		XCTAssertEqual(loads.count, 1)
		var saved = Person.createPerson()
		saved.originalPicId = UUID()
		saved.photos[0].originalPicId = saved.originalPicId
		let original = loader.editor(person: saved, onMutation: { _ in })
		_ = await original.loadFramingSource()
		XCTAssertEqual(loads.last, saved.originalPicId, "A kept original is what is framed")
		let failing = SceneConfigurator(gateway: PersonsGatewaySpy(), loadOriginal: { _ in throw CoreError.missingValue })
		let failed = failing.editor(person: .createPerson(), onMutation: { _ in })
		let missing = await failed.loadFramingSource()
		XCTAssertNil(missing)
		XCTAssertEqual(failed.error?.message, CoreError.missingValue.message)
	}

	func testThePhotoLoadedForFramingIsDiscardedWhenThePhotoChangesMeanwhile() async {
		let stored = image()
		let started = AsyncStream.makeStream(of: Void.self)
		let gate = AsyncStream.makeStream(of: Void.self)
		let loader = SceneConfigurator(
			gateway: PersonsGatewaySpy(),
			loadOriginal: { _ in
				started.continuation.yield()
				for await _ in gate.stream { break }
				return stored
			})
		let presenter = loader.editor(person: .createPerson(), onMutation: { _ in })
		let task = Task { await presenter.loadFramingSource() != nil }
		for await _ in started.stream { break }
		presenter.addPhoto(.whole(image()), from: .photos)
		gate.continuation.yield()
		let usedStaleImage = await task.value
		XCTAssertFalse(usedStaleImage)
	}

	func testOptedOutBirthdayHidesTheCountdownWithoutConfetti() {
		var person = Person.createPerson()
		person.birthday = date(year: 2020, month: 1, day: 16, hour: 6, minute: 0)
		person.celebratesBirthdays = false
		let birthday = date(year: 2027, month: 1, day: 16, hour: 8, minute: 0)
		let presenter = OverviewPresenter(calendar: calendar, locale: Locale(identifier: "en"))
		presenter.tick(person: person, now: birthday, isSelected: true)
		presenter.tick(person: person, now: birthday.addingTimeInterval(60), isSelected: false)
		presenter.tick(person: person, now: birthday.addingTimeInterval(120), isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 0)
		XCTAssertEqual(presenter.birthdayText, "")
		person.celebratesBirthdays = true
		presenter.tick(person: person, now: birthday.addingTimeInterval(180), isSelected: true)
		XCTAssertEqual(presenter.birthdayText, "Birthday today 🎂")
		XCTAssertEqual(presenter.celebration.number, 1, "Turning celebrations back on celebrates the visible birthday")
		presenter.tick(person: person, now: birthday.addingTimeInterval(240), isSelected: true)
		XCTAssertEqual(presenter.celebration.number, 1)
	}

	private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
	}

	private func image() -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let size = CGSize(width: 90, height: 120)
		return UIGraphicsImageRenderer(size: size, format: format).image { context in
			UIColor.orange.setFill()
			context.fill(CGRect(origin: .zero, size: size))
		}
	}
}

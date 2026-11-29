import Core
import SwiftUI
import XCTest

@testable import GrowingUp

/// Edit mode across several photos: a framing is kept whichever photo is framed next, one switch runs at a time, the
/// circle opens on the primary photo, and the date card's choices.
@MainActor
final class PersonEditModeTimelineTests: XCTestCase {
	private let phone = CGSize(width: 300, height: 600)
	private let gateway = PersonsGatewaySpy()
	private let analytics = AnalyticsGatewaySpy()
	private let latest = PersonPhoto(
		id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
		takenDay: CalendarDay(year: 2024, month: 1, day: 10), source: .manual, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
	private let earlier = PersonPhoto(
		id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
		takenDay: CalendarDay(year: 2021, month: 6, day: 1), source: .manual, addedAt: Date(timeIntervalSince1970: 1_700_000_001))
	private let earliest = PersonPhoto(
		id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .year,
		takenDay: CalendarDay(year: 2019, month: 1, day: 1), source: .manual, addedAt: Date(timeIntervalSince1970: 1_700_000_002))

	// MARK: - Framing across photos

	func testAFramingIsKeptAndCountedAfterAnotherPhotoIsFramed() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()
		XCTAssertTrue(mode.hasReframed)

		await mode.selectPhoto(earlier.id)
		await mode.loadPhoto()

		XCTAssertEqual(mode.editor.selectedPhotoID, earlier.id)
		let reframed = try XCTUnwrap(mode.editor.photos.first { $0.id == latest.id }?.appImage)
		XCTAssertNotEqual(reframed.id, latest.appPicId, "The first photo's new framing is rendered into its picture")
		XCTAssertFalse(mode.hasReframed, "The photo framed now opens as it is saved")
		let saved = await mode.done()
		XCTAssertTrue(saved)
		XCTAssertEqual(gateway.addPersonParameters.photos?.first { $0.id == latest.id }?.appImage.id, reframed.id)
		XCTAssertEqual(analytics.events.filter { $0 == .photoReframed }.count, 1, "The framing counts once its save lands")
	}

	func testAFramingIsKeptAndCountedAfterAPhotoIsAdded() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()

		await mode.prepareToAddPhoto()
		await mode.placePhoto(.whole(image()), from: .photos)

		let reframed = try XCTUnwrap(mode.editor.photos.first { $0.id == latest.id }?.appImage)
		XCTAssertNotEqual(reframed.id, latest.appPicId)
		XCTAssertEqual(mode.editor.photos.count, 4)
		await mode.loadPhoto()
		let saved = await mode.done()
		XCTAssertTrue(saved)
		XCTAssertEqual(gateway.addPersonParameters.photos?.first { $0.id == latest.id }?.appImage.id, reframed.id)
		XCTAssertEqual(analytics.events.filter { $0 == .photoReframed }.count, 1)
	}

	func testATapWhileAnotherPhotoIsBeingFramedIsDropped() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()

		// Queued behind the switch below, which holds every other one until its framing is rendered.
		let overlapping = Task { await mode.selectPhoto(self.earlier.id) }
		await mode.selectPhoto(earliest.id)
		await overlapping.value

		XCTAssertEqual(mode.editor.selectedPhotoID, earliest.id)
		XCTAssertFalse(mode.isTransitioningPhoto)
		let pictures = mode.editor.photos.map(\.appImage.id)
		XCTAssertFalse(pictures.contains(latest.appPicId), "The first photo was reframed")
		XCTAssertTrue(pictures.contains(earlier.appPicId) && pictures.contains(earliest.appPicId), "and no other")
	}

	func testAFramingThatNeverLandsIsNotCounted() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()
		await mode.selectPhoto(earlier.id)
		mode.editor.removePhoto(id: latest.id)
		await mode.loadPhoto()

		let saved = await mode.done()

		XCTAssertTrue(saved)
		XCTAssertFalse(analytics.events.contains(.photoReframed), "Its photo was removed before the save")
	}

	// MARK: - A photo still loading

	func testAPhotoSelectedBeforeItLoadsIsNeverFramedWithTheShownPhotosPixels() async throws {
		let mode = await framedMode()
		await mode.selectPhoto(earlier.id)

		XCTAssertNotNil(mode.photo, "The latest photo still shows, rather than a black frame")
		XCTAssertFalse(mode.isLoadedPhotoCurrent)
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()
		mode.magnify(by: 1.5)
		mode.endMagnify()
		XCTAssertFalse(mode.hasReframed, "Gestures wait for the selected photo")
		XCTAssertEqual(mode.framing, mode.savedFraming)
		mode.editor.name = "Renamed"
		let saved = await mode.done()

		XCTAssertTrue(saved)
		let photos = try XCTUnwrap(gateway.addPersonParameters.photos)
		XCTAssertEqual(photos.first { $0.id == earlier.id }?.appImage.id, earlier.appPicId, "Nothing was rendered into the selected photo")
		XCTAssertEqual(photos.first { $0.id == latest.id }?.appImage.id, latest.appPicId)
		XCTAssertFalse(analytics.events.contains(.photoReframed))

		await mode.loadPhoto()
		XCTAssertTrue(mode.isLoadedPhotoCurrent, "Once it has loaded, it can be framed")
		mode.drag(by: CGSize(width: 40, height: 0))
		mode.endDrag()
		XCTAssertTrue(mode.hasReframed)
	}

	func testTheCircleOfAPrimaryPhotoStillLoadingOpensOnItsOwnOriginal() async throws {
		var loads: [UUID] = []
		let mode = await framedMode(loadOriginal: { image in
			loads.append(image.id)
			return self.image()
		})
		await mode.selectPhoto(earlier.id)
		mode.setPhotoDate(id: earlier.id, precision: .day, takenDay: CalendarDay(year: 2025, month: 1, day: 1), ageYears: nil)
		XCTAssertEqual(mode.editor.primaryPhotoID, earlier.id)
		let shown = try XCTUnwrap(mode.photo)
		loads = []

		let opened = await mode.widgetFramingSource()
		let source = try XCTUnwrap(opened)

		XCTAssertFalse(source === shown, "Never the pixels of the photo shown before")
		XCTAssertEqual(loads, [earlier.originalPicId].compactMap { $0 })
		XCTAssertFalse(mode.isTransitioningPhoto)
	}

	func testOverlappingTransitionsHoldUntilTheLastOneEnds() async throws {
		let gate = AsyncStream.makeStream(of: Void.self)
		var gated: UUID?
		let mode = await framedMode(loadOriginal: { image in
			if image.id == gated {
				for await _ in gate.stream { break }
			}
			return self.image()
		})
		await mode.selectPhoto(earlier.id)
		await mode.loadPhoto()
		// The circle opens on the primary photo, which is not the one framed now, so it loads.
		gated = latest.originalPicId
		let circle = Task { await mode.widgetFramingSource() }
		while !mode.isTransitioningPhoto { await Task.yield() }

		await mode.prepareToAddPhoto()

		XCTAssertTrue(mode.isTransitioningPhoto, "The circle's photo is still loading")
		gate.continuation.yield()
		let source = await circle.value
		XCTAssertNotNil(source)
		XCTAssertFalse(mode.isTransitioningPhoto)
	}

	// MARK: - Circle

	func testTheCircleOpensOnItsOwnRegionOrTheCentredSquareOfANewPrimaryPhoto() async throws {
		let mode = await framedMode()
		let size = CGSize(width: 600, height: 800)
		let ownRegion = mode.editor.widgetImage?.crop
		XCTAssertEqual(mode.editor.widgetCropStart(photoSize: size), ownRegion, "The circle framed from the primary photo")

		mode.editor.removePhoto(id: latest.id)

		XCTAssertEqual(mode.editor.primaryPhotoID, earlier.id)
		let start = try XCTUnwrap(mode.editor.widgetCropStart(photoSize: size))
		XCTAssertEqual(start.minX, 0, accuracy: 0.0001)
		XCTAssertEqual(start.width, 1, accuracy: 0.0001)
		XCTAssertEqual(start.minY, 0.125, accuracy: 0.0001, "The centred square of the new primary photo")
		XCTAssertEqual(start.height, 0.75, accuracy: 0.0001)
	}

	func testACircleFramedFromAPhotoNoLongerPrimaryIsDropped() async {
		let mode = await framedMode()
		let before = mode.editor.widgetImage
		mode.editor.removePhoto(id: latest.id)
		await mode.editor.deriveWidgetPictureForPrimaryIfNeeded()
		let derived = mode.editor.widgetImage

		mode.placeWidgetPicture(.whole(image()), primaryPhotoID: latest.id)

		XCTAssertNotEqual(derived?.id, before?.id, "The circle follows the new primary photo")
		XCTAssertEqual(mode.editor.widgetImage?.id, derived?.id, "A circle of the removed photo never lands")
		mode.placeWidgetPicture(.whole(image()), primaryPhotoID: earlier.id)
		XCTAssertNotEqual(mode.editor.widgetImage?.id, derived?.id)
		XCTAssertFalse(mode.editor.widgetPictureIsDerived)
	}

	// MARK: - Date card

	func testTheDateCardReachesBeforeBirthStartsTheAgeWheelAndClearsADate() async throws {
		let mode = await framedMode()
		let birth = mode.editor.birthDay
		XCTAssertEqual(mode.earliestPhotoDay, birth.adding(months: -10), "An ultrasound can be dated")
		XCTAssertEqual(mode.photoYears.lowerBound, birth.adding(months: -10).year)
		let dated = try XCTUnwrap(mode.editor.photos.first { $0.id == earlier.id })
		XCTAssertEqual(mode.startingAge(of: dated), 3, "Dated June 2021, born March 2018")

		mode.clearPhotoDate(id: earlier.id)

		let cleared = try XCTUnwrap(mode.editor.photos.first { $0.id == earlier.id })
		XCTAssertFalse(cleared.isDated)
		XCTAssertEqual(cleared.source, .unspecified)
		XCTAssertNil(cleared.takenDay)
		XCTAssertEqual(mode.startingAge(of: cleared), 0, "An undated photo starts at the youngest age")
	}

	func testTheAgeWheelStopsAtTheOldestAgeASaveAccepts() async throws {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(byAdding: .year, value: -250, to: Date())!
		person.photos = []
		let mode = makeMode(person: person)
		await mode.editor.load()
		XCTAssertEqual(mode.photoAges, 0...PersonPhoto.maximumAgeYears)
	}

	func testClearingTheDateOfADatedLegacyPhotoMakesItAnOrdinaryOne() async throws {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.photos = []
		let mode = makeMode(person: person)
		await mode.editor.load()
		let legacy = try XCTUnwrap(mode.editor.photos.first)
		XCTAssertEqual(legacy.source, .legacy)
		mode.setPhotoDate(id: legacy.id, precision: .year, takenDay: CalendarDay(year: 2021, month: 1, day: 1), ageYears: nil)

		mode.clearPhotoDate(id: legacy.id)

		let cleared = try XCTUnwrap(mode.editor.photos.first)
		XCTAssertFalse(cleared.isDated)
		XCTAssertEqual(cleared.source, .unspecified)
	}

	func testAPhotoDatedByAgeNamesTheAgeOnce() async throws {
		let mode = await framedMode()
		mode.setPhotoDate(id: earlier.id, precision: .age, takenDay: nil, ageYears: 0)
		let baby = try XCTUnwrap(mode.editor.photos.first { $0.id == earlier.id })
		XCTAssertEqual(mode.dateText(of: baby), "under a year old")
		XCTAssertEqual(mode.summaryText(of: baby), "under a year old", "The age is the date, not said twice")
		XCTAssertEqual(mode.ageChoice(0), "Under 1")
		XCTAssertEqual(mode.ageChoice(3), "3 years")
		mode.setPhotoDate(id: earlier.id, precision: .age, takenDay: nil, ageYears: 3)
		let atThree = try XCTUnwrap(mode.editor.photos.first { $0.id == earlier.id })
		XCTAssertEqual(mode.summaryText(of: atThree), "at 3 years")
	}

	func testANewbornsOnlyAgeIsZero() async throws {
		var person = Person.createPerson()
		person.birthday = Date()
		person.photos = []
		let mode = makeMode(person: person)
		await mode.editor.load()
		XCTAssertEqual(mode.photoAges, 0...0)
		let legacy = try XCTUnwrap(mode.editor.photos.first)
		XCTAssertEqual(mode.startingAge(of: legacy), 0)
	}

	// MARK: - Helpers

	/// Edit mode on a person with three dated photos, the latest framed and loaded on a phone.
	private func framedMode(loadOriginal: ((PersonImage) async throws -> UIImage)? = nil) async -> PersonEditModePresenter {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.photos = [latest, earlier, earliest]
		person.appPicId = latest.appPicId
		person.originalPicId = latest.originalPicId
		person.widgetPicCrop = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.6, height: 0.45)
		let mode = makeMode(person: person, loadOriginal: loadOriginal)
		await mode.editor.load()
		mode.updateCanvas(phone, safeAreaInsets: EdgeInsets())
		await mode.loadPhoto()
		return mode
	}

	/// Edit mode on `person`, saving through `gateway` and tracking into `analytics`.
	private func makeMode(person: Person, loadOriginal: ((PersonImage) async throws -> UIImage)? = nil) -> PersonEditModePresenter {
		gateway.fetchPersonsResultToBeReturned = .success([person])
		gateway.editPersonResultToBeReturned = .success(person)
		let load: (PersonImage) async throws -> UIImage = { _ in self.image() }
		let configurator = SceneConfigurator(gateway: gateway, loadImage: load, loadOriginal: loadOriginal ?? load, analytics: analytics)
		let editor = configurator.editor(person: person, onMutation: { _ in })
		return PersonEditModePresenter(editor: editor, now: Date.init, calendar: .current, locale: Locale(identifier: "en"), onCancel: {})
	}

	private func image() -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let size = CGSize(width: 600, height: 800)
		return UIGraphicsImageRenderer(size: size, format: format).image { context in
			UIColor.orange.setFill()
			context.fill(CGRect(origin: .zero, size: size))
		}
	}
}

/// A gesture whose photo changed before it ended still ends, so the next photo never opens mid-framing.
extension PersonEditModeTimelineTests {
	func testAGestureEndingAfterAnotherPhotoWasSelectedEndsTheFraming() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		XCTAssertTrue(mode.isFraming)
		mode.editor.selectPhoto(earlier.id)
		XCTAssertFalse(mode.isLoadedPhotoCurrent)

		mode.endDrag()

		XCTAssertFalse(mode.isFraming, "The drag ends even though its photo is gone")

		await mode.loadPhoto()
		mode.magnify(by: 1.5)
		XCTAssertTrue(mode.isFraming)
		mode.editor.selectPhoto(earliest.id)

		mode.endMagnify()

		XCTAssertFalse(mode.isFraming, "The pinch ends even though its photo is gone")
	}

	func testAPhotoPlacedAtItsSavedFramingIsNoLongerBeingFramed() async throws {
		let mode = await framedMode()
		mode.drag(by: CGSize(width: 40, height: 0))
		XCTAssertTrue(mode.isFraming)

		mode.resetFraming()

		XCTAssertFalse(mode.isFraming)
		XCTAssertEqual(mode.framing, mode.savedFraming)
	}
}

/// Edit mode where the photos rank differently from where the person was saved.
extension PersonEditModeTimelineTests {
	/// Saved in UTC, where the photo at ten stands for the person, and edited in Los Angeles, where the June 14 photo would
	/// rank first: edit mode opens on the photo at ten, which the viewer and the widget show, the draft stays clean, and a
	/// new name alone saves the same main and widget pictures.
	func testAfterAFlightWestEditModeOpensOnThePhotoTheViewerShowsAndSavesItUnchanged() async throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var losAngeles = utc
		losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
		let now = Date(timeIntervalSince1970: 1_795_867_200)
		let added = Date(timeIntervalSince1970: 1_700_000_000)
		let atTen = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 10, addedAt: added)
		let june14 = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2020, month: 6, day: 14), addedAt: added.addingTimeInterval(1))
		var person = Person.createPerson()
		person.birthday = try XCTUnwrap(utc.date(from: DateComponents(year: 2010, month: 6, day: 15, minute: 30)))
		person.photos = [atTen, june14]
		person.appPicId = atTen.appPicId
		person.originalPicId = atTen.originalPicId
		person.widgetPicId = UUID()
		person.widgetPicCrop = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.6, height: 0.45)
		let today = CalendarDay.today(now: now, calendar: losAngeles)
		XCTAssertEqual(PersonPhoto.primary(of: person.photos, birthday: person.birthDay(in: losAngeles), today: today, calendar: losAngeles), june14)
		gateway.fetchPersonsResultToBeReturned = .success([person])
		gateway.editPersonResultToBeReturned = .success(person)
		let load: (PersonImage) async throws -> UIImage = { _ in self.image() }
		let configurator = SceneConfigurator(gateway: gateway, now: { now })
		let editor = PersonEditorPresenter(
			person: person, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: now, clock: { now }, loadImage: load, loadOriginal: load, calendar: losAngeles,
			onMutation: { _ in })
		let mode = PersonEditModePresenter(editor: editor, now: { now }, calendar: losAngeles, locale: Locale(identifier: "en"), onCancel: {})
		await editor.load()
		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertEqual(mode.editor.selectedPhotoID, atTen.id, "The photo the viewer shows")
		XCTAssertEqual(editor.primaryPhotoID, atTen.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId)
		XCTAssertFalse(editor.isDirty, "Opening edit mode changes nothing")

		editor.name = "Mia"
		let saved = await editor.save()
		XCTAssertTrue(saved)
		XCTAssertEqual(gateway.addPersonParameters.appImage?.id, atTen.appPicId)
		XCTAssertEqual(gateway.addPersonParameters.widgetImage?.id, person.widgetPicId)
		XCTAssertFalse(try gateway.addPersonParameters.changesPhotos(of: person, now: now, calendar: losAngeles))
	}
}

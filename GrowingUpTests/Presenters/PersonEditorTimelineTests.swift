import Core
import CoreData
import XCTest

@testable import GrowingUp

/// The editor's photo timeline: photos added with the date they record, dated by hand, selected for framing and removed,
/// with the widget picture following whichever photo is primary.
@MainActor
final class PersonEditorTimelineTests: XCTestCase {
	/// 28 November 2026 at noon, when the session starts.
	private let now = Date(timeIntervalSince1970: 1_795_867_200)

	func testAPhotoBringsTheCaptureDayItRecordsUnlessThatIsInTheFuture() async {
		let editor = await newPersonEditor()
		let taken = day(2020, 4, 16)
		editor.addPhoto(framed(takenOn: taken), from: .photos)
		XCTAssertEqual(editor.selectedPhoto?.precision, .day)
		XCTAssertEqual(editor.selectedPhoto?.takenDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.exifDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.source, .exif)
		editor.addPhoto(framed(), from: .camera)
		XCTAssertEqual(editor.selectedPhoto?.precision, PhotoDatePrecision.none, "A screenshot records no capture day")
		editor.addPhoto(framed(takenOn: day(2027, 1, 1)), from: .photos)
		XCTAssertEqual(editor.selectedPhoto?.precision, PhotoDatePrecision.none, "A clock set wrong cannot date a photo in the future")
		XCTAssertNil(editor.selectedPhoto?.exifDay)
		XCTAssertEqual(editor.photos.count, 3)
		XCTAssertEqual(editor.appImage?.id, editor.selectedPhoto?.appImage.id, "The added photo is the one framed")
	}

	func testTheLatestDatedPhotoIsPrimaryAndTheWidgetFollowsIt() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = editor.selectedPhotoID
		XCTAssertEqual(editor.primaryPhotoID, latest)
		XCTAssertTrue(editor.widgetPictureIsDerived)
		let widget = editor.widgetImage?.id
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let earlier = editor.selectedPhotoID
		editor.addPhoto(framed(), from: .photos)
		XCTAssertEqual(editor.primaryPhotoID, latest, "Neither an earlier nor an undated photo takes the latest one's place")
		XCTAssertEqual(editor.widgetImage?.id, widget)
		XCTAssertEqual(
			Array(editor.orderedPhotos.map(\.id).prefix(2)), [earlier, latest].compactMap { $0 }, "Dated photos from the earliest, undated ones after")

		editor.updatePhotoDate(id: try XCTUnwrap(earlier), precision: .year, takenDay: day(2025, 1, 1), ageYears: nil, source: .manual)
		XCTAssertEqual(editor.primaryPhotoID, earlier, "Dated later by hand, it becomes the latest")
		XCTAssertNotEqual(editor.widgetImage?.id, widget, "and the widget picture follows it")
		XCTAssertEqual(editor.photos.first { $0.id == earlier }?.source, .manual)
	}

	func testSelectingAnotherPhotoKeepsEachPhotosPicturesAndIsNoChange() async {
		let person = storedPerson(photos: [
			stored(precision: .day, takenDay: day(2021, 6, 1)), stored(precision: .day, takenDay: day(2024, 1, 10))
		])
		let editor = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.selectedPhotoID, person.photos[1].id, "The primary photo opens first")
		let reframed = PersonImage(uiImage: UIImage(), crop: PhotoCrop(minX: 0, minY: 0, width: 0.5, height: 1))
		editor.appImage = reframed
		editor.selectPhoto(person.photos[0].id)
		XCTAssertEqual(editor.appImage?.id, person.photos[0].appPicId)
		editor.selectPhoto(person.photos[1].id)
		XCTAssertEqual(editor.appImage, reframed, "The other photo's new framing was kept")
		editor.appImage = PersonImage(id: person.photos[1].appPicId, crop: .whole)
		editor.selectPhoto(person.photos[0].id)
		XCTAssertFalse(editor.isDirty, "Choosing which photo to frame changes nothing stored")
	}

	func testRemovingThePrimaryPhotoMovesTheSelectionAndTheWidget() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let earlier = editor.selectedPhotoID
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = try XCTUnwrap(editor.selectedPhotoID)
		let widget = editor.widgetImage?.id
		editor.removePhoto(id: latest)
		XCTAssertEqual(editor.selectedPhotoID, earlier)
		XCTAssertEqual(editor.primaryPhotoID, earlier)
		XCTAssertNotEqual(editor.widgetImage?.id, widget)
		XCTAssertNotNil(editor.widgetImage)
		editor.removeMainPhoto()
		XCTAssertTrue(editor.photos.isEmpty)
		XCTAssertNil(editor.appImage)
		XCTAssertNil(editor.widgetImage, "Without a photo, the widget picture goes too")
	}

	func testAStoredPhotoThatBecomesPrimaryGivesTheWidgetItsPictureOnceLoaded() async {
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		var loads: [UUID] = []
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(),
			loadOriginal: { image in
				loads.append(image.id)
				return Self.image(width: 900, height: 1200)
			}, now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		editor.removePhoto(id: newer.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId, "A stored photo is not in memory yet")
		await editor.deriveWidgetPictureForPrimaryIfNeeded()
		XCTAssertEqual(loads, [older.originalPicId].compactMap { $0 })
		XCTAssertNotEqual(editor.widgetImage?.id, person.widgetPicId)
		XCTAssertTrue(editor.widgetPictureIsDerived)
		await editor.deriveWidgetPictureForPrimaryIfNeeded()
		XCTAssertEqual(loads.count, 1, "Once is enough")
	}

	func testSavingSendsTheWholeTimelineWithThePrimaryPhotosPictures() async throws {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		gateway.addPersonResultToBeReturned = .success(.createPerson())
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		editor.name = "Ada"
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = editor.selectedPhoto
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let saved = await editor.save()
		XCTAssertTrue(saved)
		let parameters = try XCTUnwrap(gateway.addPersonParameters)
		XCTAssertEqual(parameters.photos?.count, 2)
		XCTAssertEqual(parameters.appImage?.id, latest?.appImage.id, "The main picture is the primary photo's, not the one framed last")
		XCTAssertEqual(parameters.originalImage?.id, latest?.originalImage?.id)
	}

	func testAPersonHasRoomForTwentyFourPhotos() async {
		let editor = await newPersonEditor()
		for _ in 0..<Constants.photosPerPersonLimit { editor.addPhoto(framed(), from: .photos) }
		XCTAssertFalse(editor.canAddPhoto)
		editor.addPhoto(framed(), from: .photos)
		XCTAssertEqual(editor.photos.count, Constants.photosPerPersonLimit)
	}

	func testAPhotoTakenAtAnAgeMovesWithTheBirthday() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(), from: .photos)
		let id = try XCTUnwrap(editor.selectedPhotoID)
		editor.updatePhotoDate(id: id, precision: .age, takenDay: day(2020, 1, 1), ageYears: 3, source: .manual)
		let dated = editor.photos.first { $0.id == id }
		XCTAssertEqual(dated?.precision, .age)
		XCTAssertNil(dated?.takenDay, "An age keeps no day, so an edited birthday moves it")
		XCTAssertEqual(dated?.ageYears, 3)
	}

	func testAPhotoTakenInTokyoAfterMidnightKeepsItsDayWhenImportedInNewYork() async throws {
		var newYork = Calendar(identifier: .gregorian)
		newYork.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
		// 11:20 on May 9, 2025 in New York, five minutes after the photo was taken at 00:15 on May 10 in Tokyo.
		let importedAt = Date(timeIntervalSince1970: 1_746_803_700 + 300)
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		gateway.addPersonResultToBeReturned = .success(.createPerson())
		let configurator = SceneConfigurator(gateway: gateway, now: { importedAt })
		let editor = PersonEditorPresenter(
			person: nil, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: importedAt, clock: { importedAt }, calendar: newYork, onMutation: { _ in })
		await editor.load()
		editor.name = "Ada"
		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		let may10 = day(2025, 5, 10)
		XCTAssertEqual(editor.photoToday, day(2025, 5, 9))

		editor.addPhoto(framed(takenOn: may10), from: .photos)

		let added = try XCTUnwrap(editor.selectedPhoto)
		XCTAssertEqual(added.precision, .day)
		XCTAssertEqual(added.takenDay, may10, "The day on the camera's clock where it was taken")
		XCTAssertEqual(added.exifDay, may10)
		XCTAssertEqual(added.source, .exif)
		XCTAssertEqual(editor.primaryPhotoID, added.id)
		let photo = Self.image(width: 900, height: 1200)
		editor.addPhoto(FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: may10, dateSource: .manual), from: .camera)
		XCTAssertFalse(try XCTUnwrap(editor.selectedPhoto).isDated, "A day set by hand is never later than today here")

		let saved = await editor.save()

		XCTAssertTrue(saved)
		let stored = try XCTUnwrap(gateway.addPersonParameters.photos?.first { $0.id == added.id })
		XCTAssertEqual(stored.takenDay, may10)
		XCTAssertEqual(stored.exifDay, may10)
		XCTAssertEqual(stored.source, .exif)
		XCTAssertEqual(
			stored.photo.anchorDay(birthday: editor.birthDay, today: editor.photoToday, calendar: newYork), editor.photoToday,
			"On the timeline it stands at today here until today catches up")
	}

	func testAnAgeIsKeptWithinTheAgesThePersonHasReached() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(), from: .photos)
		let id = try XCTUnwrap(editor.selectedPhotoID)
		XCTAssertEqual(editor.maximumPhotoAge, 8, "Born in March 2018")
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: 250, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 8, "No age the person has not reached")
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: -3, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 0)
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: nil, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 0, "An age without years changes nothing")
	}

	// MARK: - Helpers

	private func newPersonEditor() async -> PersonEditorPresenter {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		return editor
	}

	private func storedPerson(photos: [PersonPhoto]) -> Person {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.photos = photos
		person.appPicId = photos.last?.appPicId
		person.originalPicId = photos.last?.originalPicId
		person.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		return person
	}

	private func stored(precision: PhotoDatePrecision, takenDay: CalendarDay?) -> PersonPhoto {
		PersonPhoto(id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: precision, takenDay: takenDay, addedAt: now)
	}

	private func framed(takenOn day: CalendarDay? = nil) -> FramedPhoto {
		let photo = Self.image(width: 900, height: 1200)
		return FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: day, dateSource: .exif)
	}

	private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
		CalendarDay(year: year, month: month, day: day)
	}

	private static func image(width: Int, height: Int) -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let size = CGSize(width: width, height: height)
		return UIGraphicsImageRenderer(size: size, format: format).image { context in
			UIColor.orange.setFill()
			context.fill(CGRect(origin: .zero, size: size))
		}
	}
}

/// Ages kept within an edited birthday, and a save that reaches the store after midnight.
extension PersonEditorTimelineTests {
	/// Born in March 2020, with a photo dated at six and one taken today: the birthday moves to March 2021, so the person is
	/// five, and the photo at six comes down to five rather than lie ahead of today, where it would outrank the photo taken
	/// today; that one stays primary today and tomorrow, and the widget picture with it, and the save is accepted.
	func testAYoungerBirthdayBringsAnAgeAheadOfTodayDownToTheAgeReached() async throws {
		let calendar = Calendar.autoupdatingCurrent
		let today = CalendarDay.today(now: now, calendar: calendar)
		let atSix = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 6, source: .manual,
			addedAt: now.addingTimeInterval(-60))
		let takenToday = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day, takenDay: today, source: .exif,
			exifDay: today, addedAt: now)
		var person = storedPerson(photos: [atSix, takenToday])
		person.birthday = Calendar.current.date(from: DateComponents(year: 2020, month: 3, day: 2))!
		person.widgetPicId = UUID()
		let gateway = PersonsGatewaySpy()
		gateway.editPersonResultToBeReturned = .success(person)
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.primaryPhotoID, takenToday.id)
		let widget = editor.widgetImage

		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2021, month: 3, day: 2))!

		XCTAssertEqual(editor.maximumPhotoAge, 5)
		XCTAssertEqual(editor.photos.first { $0.id == atSix.id }?.ageYears, 5, "Six, not reached yet, comes down to five")
		XCTAssertEqual(editor.primaryPhotoID, takenToday.id, "The photo taken today still stands for the person")
		XCTAssertEqual(editor.widgetImage, widget, "and the widget picture stays with it")
		let photos = editor.photos.map(\.photo)
		for day in [today, today.adding(days: 1)] {
			XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: editor.birthDay, today: day, calendar: calendar)?.id, takenToday.id, "\(day)")
		}
		XCTAssertFalse(photos.contains { $0.hasApproximateDateAhead(of: today, birthday: editor.birthDay, calendar: calendar) })

		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2020, month: 3, day: 2))!
		XCTAssertEqual(editor.photos.first { $0.id == atSix.id }?.ageYears, 6, "The birthday moved back gives the age back")
		XCTAssertEqual(editor.primaryPhotoID, takenToday.id)
		XCTAssertEqual(editor.widgetImage, widget)
		XCTAssertFalse(editor.isDirty, "A typo corrected leaves nothing to save")
		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2021, month: 3, day: 2))!
		XCTAssertEqual(editor.photos.first { $0.id == atSix.id }?.ageYears, 5)

		let saved = await editor.save()
		XCTAssertTrue(saved)
		let parameters = try XCTUnwrap(gateway.addPersonParameters)
		XCTAssertNoThrow(try parameters.savedTimeline(replacing: person.photos, storedBirthday: person.birthday, now: now, calendar: calendar))
		XCTAssertEqual(parameters.photos?.first { $0.id == atSix.id }?.ageYears, 5)
	}

	/// A person saved before photos had a timeline gets a photo taken today, and Done is tapped a minute before midnight:
	/// the save reaches the store after it. The `.legacy` photo goes as an ordinary undated one, so the store keeps the new
	/// photo primary on the new day, where the `.legacy` photo would count as taken that day and take the main picture
	/// back while the widget kept the new photo's circle. The draft keeps its `.legacy` photo in case the save fails.
	func testASaveThatReachesTheStoreAfterMidnightKeepsTheNewPhotoPrimaryForTheAppAndTheWidget() async throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		// 23:59 UTC on November 28, 2026, and a minute later, when the store saves.
		let beforeMidnight = Date(timeIntervalSince1970: 1_795_910_340)
		let afterMidnight = beforeMidnight.addingTimeInterval(60)
		let legacyPicture = UUID()
		var person = Person.createPerson()
		person.birthday = utc.date(from: DateComponents(year: 2018, month: 3, day: 2, hour: 12))!
		person.createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		person.appPicId = legacyPicture
		person.originalPicId = nil
		person.photos = []
		let gateway = PersonsGatewaySpy()
		gateway.editPersonResultToBeReturned = .success(person)
		let configurator = SceneConfigurator(gateway: gateway, now: { beforeMidnight })
		let editor = PersonEditorPresenter(
			person: person, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: beforeMidnight, clock: { beforeMidnight }, calendar: utc, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.primaryPhotoID, legacyPicture, "The upgraded person's photo")

		editor.addPhoto(framed(takenOn: day(2026, 11, 28)), from: .photos)
		let fresh = try XCTUnwrap(editor.selectedPhoto)
		XCTAssertEqual(editor.primaryPhotoID, fresh.id)
		let widget = try XCTUnwrap(editor.widgetImage, "The widget picture is framed from the new photo")
		let saved = await editor.save()

		XCTAssertTrue(saved)
		let parameters = try XCTUnwrap(gateway.addPersonParameters)
		XCTAssertEqual(parameters.photos?.first { $0.id == legacyPicture }?.source, .unspecified, "Saved as an ordinary photo")
		XCTAssertEqual(editor.photos.first { $0.id == legacyPicture }?.source, .legacy, "The draft keeps its photo as it was")
		let stack = InMemoryCoreDataStack()
		let context = stack.persistentContainer.viewContext
		let stored = try context.performAndWait {
			let record = CoreDataPerson(context: context)
			record.name = person.name
			record.birthdate = person.birthday
			record.createdDate = person.createdDate
			record.appPicId = legacyPicture.uuidString
			try record.populate(with: parameters, now: afterMidnight, calendar: utc)
			try context.save()
			return record.person
		}
		XCTAssertEqual(stored.appPicId, fresh.appImage.id, "The app shows the new photo")
		XCTAssertEqual(stored.widgetPicId, widget.id, "and the widget the circle framed from it")
		let tomorrow = CalendarDay.today(now: afterMidnight, calendar: utc)
		XCTAssertEqual(stored.primaryPhoto(today: tomorrow, calendar: utc)?.id, fresh.id)
	}
}

/// A day of birth kept across time zones and midnight, and a save that crosses midnight.
extension PersonEditorTimelineTests {
	/// Born at noon UTC on November 29, 2020, with a photo saved at six on the sixth birthday, and edited in Los Angeles,
	/// where it is still November 28: a new time of birth alone keeps the photo at six, which the store accepts unchanged.
	func testATimeOfBirthCorrectedAfterAFlightWestKeepsTheAgeAPhotoWasSavedAt() async throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var losAngeles = utc
		losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
		// 06:00 UTC on November 29, 2026: 22:00 on November 28 in Los Angeles.
		let later = Date(timeIntervalSince1970: 1_795_932_000)
		let atSix = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 6, source: .manual, addedAt: now)
		var person = storedPerson(photos: [atSix])
		person.birthday = try XCTUnwrap(utc.date(from: DateComponents(year: 2020, month: 11, day: 29, hour: 12)))
		let configurator = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { later })
		let editor = PersonEditorPresenter(
			person: person, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: later, clock: { later }, calendar: losAngeles, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.maximumPhotoAge, 5, "In Los Angeles the sixth birthday is tomorrow")

		editor.timeOfBirth = try XCTUnwrap(losAngeles.date(from: DateComponents(year: 2020, month: 11, day: 29, hour: 5)))

		XCTAssertEqual(editor.birthDay, person.birthDay(in: losAngeles), "The same day of birth")
		XCTAssertEqual(editor.photos.first?.ageYears, 6)
		XCTAssertTrue(editor.isDirty)
		let parameters = AddPersonParameters(
			name: editor.name, dayOfBirth: editor.birthday, timeOfBirth: editor.birthday, appImage: nil, widgetImage: nil, isOnWidget: false,
			celebratesBirthdays: true, originalImage: nil, photos: editor.photos)
		XCTAssertNoThrow(
			try parameters.savedTimeline(replacing: person.photos, storedBirthday: person.birthday, now: later, calendar: losAngeles))
	}

	/// A photo at six comes down to five when the sixth birthday moves to tomorrow, and goes back to six at midnight.
	func testMidnightGivesBackAnAgeAYoungerBirthdayBroughtDown() async throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var current = Date(timeIntervalSince1970: 1_795_910_340)
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let configurator = SceneConfigurator(gateway: gateway, now: { current })
		let editor = PersonEditorPresenter(
			person: nil, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: current, clock: { current }, calendar: utc, onMutation: { _ in })
		await editor.load()
		editor.dayOfBirth = try XCTUnwrap(utc.date(from: DateComponents(year: 2018, month: 3, day: 2)))
		editor.addPhoto(framed(), from: .photos)
		let id = try XCTUnwrap(editor.selectedPhotoID)
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: 6, source: .manual)
		editor.dayOfBirth = try XCTUnwrap(utc.date(from: DateComponents(year: 2020, month: 11, day: 29)))
		XCTAssertEqual(editor.photos.first?.ageYears, 5)

		current = current.addingTimeInterval(120)
		editor.refreshToday()

		XCTAssertEqual(editor.photos.first?.ageYears, 6, "Six is reachable on the new day")
	}

	/// A person saved before timelines gets a photo taken today, pinned to the widget, and midnight passes while the save
	/// checks the widget's places: the save still sends the new photo as the main picture beside the circle framed from
	/// it, where the `.legacy` photo would count as taken on the new day and take the main picture alone.
	func testASaveThatCrossesMidnightWhileCheckingTheWidgetSendsOnePhotoForTheAppAndTheWidget() async throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var current = Date(timeIntervalSince1970: 1_795_910_340)
		let legacyPicture = UUID()
		var person = Person.createPerson()
		person.birthday = try XCTUnwrap(utc.date(from: DateComponents(year: 2018, month: 3, day: 2, hour: 12)))
		person.createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		person.appPicId = legacyPicture
		person.photos = []
		person.isOnWidget = true
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([person])
		gateway.editPersonResultToBeReturned = .success(person)
		let configurator = SceneConfigurator(gateway: gateway, now: { current })
		let editor = PersonEditorPresenter(
			person: person, addUseCase: configurator.addUseCase, editUseCase: configurator.editUseCase, removeUseCase: configurator.removeUseCase,
			fetchUseCase: configurator.fetchUseCase, now: current, clock: { current }, calendar: utc, onMutation: { _ in })
		await editor.load()
		editor.addPhoto(framed(takenOn: day(2026, 11, 28)), from: .photos)
		let fresh = try XCTUnwrap(editor.selectedPhoto)
		let widget = try XCTUnwrap(editor.widgetImage)
		gateway.onFetchWidgetPersons = {
			current = current.addingTimeInterval(120)
			editor.refreshToday()
		}

		let saved = await editor.save()

		XCTAssertTrue(saved)
		XCTAssertEqual(gateway.addPersonParameters.appImage?.id, fresh.appImage.id)
		XCTAssertEqual(gateway.addPersonParameters.widgetImage?.id, widget.id)
		XCTAssertEqual(gateway.addPersonParameters.photos?.first { $0.id == legacyPicture }?.source, .unspecified)
	}
}

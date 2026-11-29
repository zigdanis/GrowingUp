import XCTest

@testable import Core
@testable import GrowingUp

/// An editor opened before another edit landed: a name, a birthday, the birthday celebrations or the place on the widget
/// keeps the change only one of the edits made, a field both changed is refused, and a birthday that would hand the
/// primary photo to another photo, or put a photo's date ahead of today, is refused before anything is written.
final class CachePersonsGatewayStaleEditTests: XCTestCase {
	private var sut: CachePersonsGateway!
	private let coreDataGatewaySpy = PersonsGatewaySpy()
	private let imageStoreSpy = ImageStoreSpy()

	override func setUp() {
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy)
	}

	/// What the stale editor saves: its timeline and circle as it opened them, with `photos` in place of the timeline.
	private func staleEdit(of stale: Person, photos: [PersonPhotoDraft]? = nil) -> AddPersonParameters {
		var parameters = AddPersonParameters(
			name: stale.name, dayOfBirth: Date(), timeOfBirth: Date(),
			appImage: stale.appPicId.map { PersonImage(id: $0, uiImage: nil, crop: stale.appPicCrop) },
			widgetImage: stale.widgetPicId.map { PersonImage(id: $0, uiImage: nil, crop: stale.widgetPicCrop) }, isOnWidget: false)
		parameters.originalImage = stale.originalPicId.map { PersonImage(id: $0, uiImage: nil) }
		parameters.photos = photos ?? stale.photos.map(PersonPhotoDraft.init)
		return parameters
	}

	/// Born January 2020, with a photo taken in June 2023. One editor adds a photo dated at four, which, from January
	/// 2024, stands for the person; another, opened before that, moves the birthday to January 2019 and leaves the photos
	/// alone. Four then falls in January 2023, which would hand the main picture back to the June photo while the widget
	/// kept the age photo's picture, so the edit is refused before anything is written.
	func testABirthdayFromAStaleEditorThatWouldMoveThePrimaryPhotoIsRefused() async throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let noon = { (year: Int, month: Int, day: Int) in calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
		sut = CachePersonsGateway(
			coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: calendar, now: { noon(2026, 11, 28) })
		let june = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2023, month: 6, day: 10), source: .exif, addedAt: noon(2024, 1, 1))
		var stale = Person(
			id: UUID(), name: "John", birthday: noon(2020, 1, 15), appPicId: june.appPicId, widgetPicId: june.appPicId, isOnWidget: true,
			createdDate: noon(2024, 1, 1), originalPicId: june.originalPicId, appPicCrop: june.appPicCrop, photos: [june])
		stale.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		let atFour = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 4, source: .manual,
			addedAt: noon(2025, 2, 1))
		var saved = stale
		saved.photos = [june, atFour]
		saved.appPicId = atFour.appPicId
		saved.originalPicId = atFour.originalPicId
		saved.widgetPicId = atFour.appPicId
		saved.widgetPicCrop = nil
		XCTAssertEqual(saved.primaryPhoto(today: CalendarDay(year: 2026, month: 11, day: 28), calendar: calendar), atFour)
		coreDataGatewaySpy.library = [saved]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		var parameters = staleEdit(of: stale)
		parameters.dayOfBirth = noon(2019, 1, 15)
		parameters.timeOfBirth = noon(2019, 1, 15)

		do {
			_ = try await sut.edit(person: stale, with: parameters)
			XCTFail("A birthday that hands the newer photos' primary to another photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged)
		}

		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled, "Nothing changes in the store")
		XCTAssertEqual(coreDataGatewaySpy.library, [saved])
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing is removed")

		parameters.dayOfBirth = noon(2020, 2, 15)
		parameters.timeOfBirth = noon(2020, 2, 15)
		_ = try await sut.edit(person: stale, with: parameters)
		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.photos?.map(\.photo), saved.photos, "A birthday that keeps the primary photo saves over the newer photos")
		XCTAssertEqual(written.widgetImage?.id, saved.widgetPicId)
	}

	private var utc: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		return calendar
	}

	private func noon(_ year: Int, _ month: Int, _ day: Int) -> Date {
		utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
	}

	/// Born January 15, 2020, with a photo taken in June 2023, as both editors opened them, on November 28, 2026.
	private func staleWithBirthday() -> Person {
		let now = noon(2026, 11, 28)
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: utc, now: { now })
		let june = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2023, month: 6, day: 10), source: .exif, addedAt: noon(2024, 1, 1))
		var stale = Person(
			id: UUID(), name: "John", birthday: noon(2020, 1, 15), appPicId: june.appPicId, widgetPicId: june.appPicId, isOnWidget: true,
			createdDate: noon(2024, 1, 1), originalPicId: june.originalPicId, appPicCrop: june.appPicCrop, photos: [june])
		stale.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		return stale
	}

	/// What the stale editor saves when it changes nothing but what `change` does.
	private func staleEdit(of stale: Person, _ change: (inout AddPersonParameters) -> Void) -> AddPersonParameters {
		var parameters = staleEdit(of: stale)
		parameters.dayOfBirth = stale.birthday
		parameters.timeOfBirth = stale.birthday
		parameters.isOnWidget = stale.isOnWidget
		parameters.celebratesBirthdays = stale.celebratesBirthdays
		change(&parameters)
		return parameters
	}

	/// Asserts that the stale editor's edit, which changes what `change` does, is refused over `saved`, which changed the
	/// same `field`, leaving the store as it was.
	private func assertRefused(
		_ field: String, over saved: Person, from stale: Person, file: StaticString = #filePath, line: UInt = #line,
		_ change: (inout AddPersonParameters) -> Void
	) async {
		coreDataGatewaySpy.library = [saved]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		do {
			_ = try await sut.edit(person: stale, with: staleEdit(of: stale, change))
			XCTFail("The \(field) both edits changed is refused", file: file, line: line)
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged, field, file: file, line: line)
		}
		XCTAssertEqual(coreDataGatewaySpy.library, [saved], field, file: file, line: line)
	}

	/// One editor corrects the birthday to January 10 and adds a baby photo, which leaves the June photo primary; another,
	/// opened before, renames the person: the new name, the corrected birthday and the baby photo are all saved.
	func testANameFromAStaleEditorKeepsTheBirthdayAndThePhotosAnotherEditSaved() async throws {
		let stale = staleWithBirthday()
		let baby = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2020, month: 2, day: 1), source: .exif, addedAt: noon(2026, 11, 27))
		var saved = stale
		saved.birthday = noon(2020, 1, 10)
		saved.photos = stale.photos + [baby]
		XCTAssertEqual(saved.primaryPhoto(today: CalendarDay(year: 2026, month: 11, day: 28), calendar: utc)?.appPicId, saved.appPicId)
		coreDataGatewaySpy.library = [saved]
		var renamed = saved
		renamed.name = "Johnny"
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(renamed)

		_ = try await sut.edit(person: stale, with: staleEdit(of: stale) { $0.name = "Johnny" })

		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.name, "Johnny", "The new name is saved")
		XCTAssertEqual(written.combinedDate(in: utc), saved.birthday, "The corrected birthday stays")
		XCTAssertEqual(written.photos?.map(\.photo), saved.photos, "The baby photo stays")
		XCTAssertEqual(written.appImage?.id, saved.appPicId)
		XCTAssertEqual(written.widgetImage?.id, saved.widgetPicId)
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing is removed")
	}

	/// One editor corrects the birthday or the name; another, opened before, changes the same field to something else: it
	/// is refused before any file or record is touched. The same change twice, as the celebrations turned off by both, is
	/// no conflict, and a field only the other edit changed stays as it saved it.
	func testAFieldAnotherEditChangedMeanwhileIsRefusedWhenChangedAgain() async throws {
		let stale = staleWithBirthday()
		var corrected = stale
		corrected.birthday = noon(2020, 1, 10)
		var renamed = stale
		renamed.name = "Jack"
		let otherBirthday = noon(2019, 12, 1)
		await assertRefused("birthday", over: corrected, from: stale) { parameters in
			parameters.dayOfBirth = otherBirthday
			parameters.timeOfBirth = otherBirthday
		}
		await assertRefused("name", over: renamed, from: stale) { $0.name = "Johnny" }
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled, "Nothing changes in the store")
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing is removed")

		var quiet = stale
		quiet.celebratesBirthdays = false
		coreDataGatewaySpy.library = [quiet]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(quiet)
		_ = try await sut.edit(person: stale, with: staleEdit(of: stale) { $0.celebratesBirthdays = false })
		XCTAssertFalse(try XCTUnwrap(coreDataGatewaySpy.addPersonParameters).celebratesBirthdays, "The same change twice saves")

		coreDataGatewaySpy.library = [corrected]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(corrected)
		_ = try await sut.edit(person: stale, with: staleEdit(of: stale) { $0.celebratesBirthdays = false })
		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.combinedDate(in: utc), corrected.birthday, "The birthday only the other edit corrected stays")
		XCTAssertFalse(written.celebratesBirthdays, "and the celebrations this one turned off are saved")
	}

	/// One editor moves the birthday a year later, so the person is five; another, opened before, dates a new photo at six,
	/// which that birthday puts ahead of today: refused, as no save accepts it. One dated at five saves, with the newer
	/// birthday.
	func testAPhotoFromAStaleEditorThatTheNewerBirthdayPutsAheadOfTodayIsRefused() async throws {
		let stale = staleWithBirthday()
		var later = stale
		later.birthday = noon(2021, 1, 15)
		coreDataGatewaySpy.library = [later]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(later)
		func dated(at years: Int) -> AddPersonParameters {
			let photo = PersonPhotoDraft(
				id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), precision: .age,
				ageYears: years, source: .manual, addedAt: noon(2026, 11, 28))
			return staleEdit(of: stale) { parameters in
				parameters.photos = stale.photos.map(PersonPhotoDraft.init) + [photo]
				parameters.appImage = photo.appImage
				parameters.originalImage = photo.originalImage
				parameters.widgetImage = PersonImage(uiImage: UIImage(), crop: .whole)
			}
		}

		do {
			_ = try await sut.edit(person: stale, with: dated(at: 6))
			XCTFail("Six, which the newer birthday has not reached, is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged)
		}
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")

		_ = try await sut.edit(person: stale, with: dated(at: 5))
		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.combinedDate(in: utc), later.birthday, "The newer birthday stays")
		XCTAssertEqual(written.photos?.last?.ageYears, 5)
	}

	/// Born November 29, 2020, with a photo dated at six, opened on November 28, 2026 west of where the sixth birthday has
	/// begun, so the age lies ahead of today. One editor corrects the birthday to November 28; another, opened before,
	/// only renames the person. Its photos are checked against the birthday it opened them with, which they were saved
	/// with, so the new name saves with the corrected birthday and the photo at six.
	func testANameFromAStaleEditorSavesBesideAnAgeAheadOfTodayAndTheCorrectedBirthday() async throws {
		let now = noon(2026, 11, 28)
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: utc, now: { now })
		let atSix = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 6, source: .manual,
			addedAt: noon(2026, 11, 27))
		let stale = Person(
			id: UUID(), name: "John", birthday: noon(2020, 11, 29), appPicId: atSix.appPicId, widgetPicId: UUID(), isOnWidget: false,
			createdDate: noon(2024, 1, 1), originalPicId: atSix.originalPicId, appPicCrop: atSix.appPicCrop, photos: [atSix])
		XCTAssertTrue(
			atSix.hasApproximateDateAhead(of: .today(now: now, calendar: utc), birthday: stale.birthDay(in: utc), calendar: utc))
		var corrected = stale
		corrected.birthday = noon(2020, 11, 28)
		coreDataGatewaySpy.library = [corrected]
		var renamed = corrected
		renamed.name = "Johnny"
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(renamed)

		_ = try await sut.edit(person: stale, with: staleEdit(of: stale) { $0.name = "Johnny" })

		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.name, "Johnny", "The new name is saved")
		XCTAssertEqual(written.combinedDate(in: utc), corrected.birthday, "The corrected birthday stays")
		XCTAssertEqual(written.photos?.map(\.photo), [atSix], "The photo at six stays")
		XCTAssertEqual(written.widgetImage?.id, stale.widgetPicId)
	}

	/// A name stored with spaces around it, as before names were trimmed, which another edit saved trimmed while turning
	/// the celebrations off: a new name from an editor opened before is no conflict with that.
	func testANameStoredWithSpacesAroundItIsNoConflictOnceAnotherEditTrimmedIt() async throws {
		var stale = staleWithBirthday()
		stale.name = " John\n"
		var trimmed = stale
		trimmed.name = "John"
		trimmed.celebratesBirthdays = false
		coreDataGatewaySpy.library = [trimmed]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(trimmed)

		_ = try await sut.edit(person: stale, with: staleEdit(of: stale) { $0.name = "Johnny" })

		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.name, "Johnny")
		XCTAssertFalse(written.celebratesBirthdays, "The celebrations the other edit turned off stay off")
	}
}

/// A stale birthday beside the primary photo another edit stored, which ranks differently here.
extension CachePersonsGatewayStaleEditTests {
	/// Another edit stored the photo at four as primary, with the widget picture framed from it, where it ranked first;
	/// here the June 2025 photo ranks first with either birthday. A stale editor's new birthday would leave the photo at
	/// four primary beside a timeline that ranks another first, so it is refused rather than compared ranking to ranking.
	func testABirthdayFromAStaleEditorIsCheckedAgainstTheStoredPrimaryPhoto() async throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		sut = CachePersonsGateway(
			coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: calendar, now: { self.noon(2026, 11, 28) })
		let june = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2025, month: 6, day: 10), source: .exif, addedAt: noon(2025, 6, 11))
		let atFour = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 4, source: .manual,
			addedAt: noon(2025, 7, 1))
		let stale = Person(
			id: UUID(), name: "John", birthday: noon(2020, 1, 15), appPicId: june.appPicId, widgetPicId: june.appPicId, isOnWidget: true,
			createdDate: noon(2024, 1, 1), originalPicId: june.originalPicId, appPicCrop: june.appPicCrop, photos: [june])
		var saved = stale
		saved.photos = [june, atFour]
		saved.appPicId = atFour.appPicId
		saved.originalPicId = atFour.originalPicId
		saved.widgetPicId = atFour.appPicId
		let today = CalendarDay(year: 2026, month: 11, day: 28)
		XCTAssertEqual(PersonPhoto.primary(of: saved.photos, birthday: saved.birthDay(in: calendar), today: today, calendar: calendar), june)
		coreDataGatewaySpy.library = [saved]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		var parameters = staleEdit(of: stale)
		parameters.dayOfBirth = noon(2019, 1, 15)
		parameters.timeOfBirth = noon(2019, 1, 15)

		do {
			_ = try await sut.edit(person: stale, with: parameters)
			XCTFail("The stored primary photo would no longer stand for the person with the new birthday")
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged)
		}
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)
	}
}

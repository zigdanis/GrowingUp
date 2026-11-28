//
//  CachePersonsGatewayTests.swift
//  GrowingUpTests
//
//  Created by zigdanis on 06/04/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import XCTest

@testable import Core
@testable import GrowingUp

final class CachePersonsGatewayTests: XCTestCase {

	private var sut: CachePersonsGateway!
	private let coreDataGatewaySpy = PersonsGatewaySpy()
	private let imageStoreSpy = ImageStoreSpy()

	override func setUp() {
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy)
	}

	func testAddSavesImagesBeforeCoreData() async throws {
		let parameters = parameters(appImage: PersonImage(uiImage: UIImage()), widgetImage: PersonImage(uiImage: UIImage()))
		let expectedPerson = Person.createPerson()
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(expectedPerson)
		var events = [String]()
		imageStoreSpy.onSave = { events.append("save") }
		coreDataGatewaySpy.onAdd = { events.append("database") }

		let person = try await sut.add(parameters: parameters)
		XCTAssertEqual(person, expectedPerson)
		XCTAssertEqual(events, ["save", "save", "database"])
	}

	func testAddRollsBackPartialImageSaveAndSkipsCoreData() async {
		let parameters = parameters(appImage: PersonImage(uiImage: UIImage()), widgetImage: PersonImage(uiImage: UIImage()))
		imageStoreSpy.saveErrorAtCall = 2

		do {
			_ = try await sut.add(parameters: parameters)
			XCTFail("Expected image save failure")
		} catch {
			XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), imageStoreSpy.savedImages.map(\.id))
		}
	}

	func testEditCommitsNewImageBeforeDeletingReplacedImage() async throws {
		let oldAppID = UUID()
		let person = person(appPicID: oldAppID, widgetPicID: nil)
		let newAppImage = PersonImage(uiImage: UIImage())
		let parameters = parameters(appImage: newAppImage, widgetImage: nil)
		coreDataGatewaySpy.library = [person]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(person, app: newAppImage.id))
		var events = [String]()
		imageStoreSpy.onSave = { events.append("save") }
		coreDataGatewaySpy.onEdit = { events.append("database") }
		imageStoreSpy.onDelete = { events.append("delete") }

		_ = try await sut.edit(person: person, with: parameters)
		XCTAssertEqual(events, ["save", "database", "delete"])
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [oldAppID])
	}

	func testEditRollsBackNewImageWhenCoreDataFails() async {
		let oldAppID = UUID()
		let person = person(appPicID: oldAppID, widgetPicID: nil)
		let newAppImage = PersonImage(uiImage: UIImage())
		coreDataGatewaySpy.editPersonResultToBeReturned = .failure(.coreDataSaveFailed)

		do {
			_ = try await sut.edit(person: person, with: parameters(appImage: newAppImage, widgetImage: nil))
			XCTFail("Expected Core Data failure")
		} catch {
			XCTAssertEqual(error as? CoreError, .coreDataSaveFailed)
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [newAppImage.id])
			XCTAssertFalse(imageStoreSpy.deletedImages.map(\.id).contains(oldAppID))
		}
	}

	func testRemoveReportsCoreDataSuccessAfterBestEffortImageCleanup() async throws {
		let person = Person.createPerson()
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())
		imageStoreSpy.deleteError = CoreError.unknownError
		var events = [String]()
		coreDataGatewaySpy.onRemove = { events.append("database") }
		imageStoreSpy.onDelete = { events.append("delete") }

		try await sut.remove(person: person)
		XCTAssertEqual(events, ["database", "delete", "delete"])
	}

	func testAsyncAddHonorsCancellationBeforeSideEffects() async {
		let operation = Task {
			// Cancel before invoking the gateway, regardless of when the child task is scheduled.
			withUnsafeCurrentTask { $0?.cancel() }
			return try await sut.add(parameters: parameters(appImage: PersonImage(uiImage: UIImage()), widgetImage: nil))
		}

		do {
			_ = try await operation.value
			XCTFail("Expected cancellation")
		} catch is CancellationError {
			XCTAssertTrue(imageStoreSpy.savedImages.isEmpty)
			XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
		} catch {
			XCTFail("Expected CancellationError, got \(error)")
		}
	}

	private func parameters(
		appImage: PersonImage?, widgetImage: PersonImage?, originalImage: PersonImage? = nil
	) -> AddPersonParameters {
		AddPersonParameters(
			name: "John", dayOfBirth: Date(), timeOfBirth: Date(),
			appImage: appImage, widgetImage: widgetImage, isOnWidget: false, originalImage: originalImage)
	}

	/// `person` as the store returns them once their main, widget and original pictures are these.
	private func edited(_ person: Person, app: UUID?, widget: UUID?? = nil, original: UUID?? = nil) -> Person {
		var edited = person
		edited.appPicId = app
		if let widget { edited.widgetPicId = widget }
		if let original { edited.originalPicId = original }
		edited.photos = []
		return edited
	}

	private func person(appPicID: UUID?, widgetPicID: UUID?, originalPicID: UUID? = nil) -> Person {
		Person(
			id: UUID(), name: "John", birthday: Date(), appPicId: appPicID, widgetPicId: widgetPicID,
			isOnWidget: false, createdDate: Date(), originalPicId: originalPicID)
	}
}

/// A person's original photo, kept beside the pictures framed from it.
extension CachePersonsGatewayTests {
	func testANewPhotoStoresItsOriginalBesideThePicturesBeforeCoreData() async throws {
		let original = PersonImage(uiImage: UIImage())
		let parameters = parameters(
			appImage: PersonImage(uiImage: UIImage(), crop: .whole), widgetImage: PersonImage(uiImage: UIImage()), originalImage: original)
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(Person.createPerson())
		var events = [String]()
		imageStoreSpy.onSave = { events.append("save") }
		coreDataGatewaySpy.onAdd = { events.append("database") }

		_ = try await sut.add(parameters: parameters)
		XCTAssertEqual(events, ["save", "save", "save", "database"])
		XCTAssertEqual(imageStoreSpy.savedImages.map(\.id), [parameters.appImage?.id, parameters.widgetImage?.id].compactMap { $0 })
		XCTAssertEqual(imageStoreSpy.savedOriginals.map(\.id), [original.id], "The original is stored as an original")
	}

	func testAFailedOriginalSaveRollsBackThePicturesAndSkipsCoreData() async {
		let parameters = parameters(
			appImage: PersonImage(uiImage: UIImage()), widgetImage: PersonImage(uiImage: UIImage()),
			originalImage: PersonImage(uiImage: UIImage()))
		imageStoreSpy.saveErrorAtCall = 3

		do {
			_ = try await sut.add(parameters: parameters)
			XCTFail("Expected image save failure")
		} catch {
			XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), imageStoreSpy.savedImages.map(\.id))
		}
	}

	func testAMainPictureThatBecameTheOriginalStaysStored() async throws {
		let legacyAppID = UUID()
		let widgetID = UUID()
		let person = person(appPicID: legacyAppID, widgetPicID: widgetID)
		let reframed = PersonImage(uiImage: UIImage(), crop: PhotoCrop(minX: 0.1, minY: 0.1, width: 0.5, height: 0.8))
		coreDataGatewaySpy.library = [person]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(person, app: reframed.id, original: legacyAppID))

		_ = try await sut.edit(
			person: person,
			with: parameters(appImage: reframed, widgetImage: PersonImage(id: widgetID), originalImage: PersonImage(id: legacyAppID)))
		XCTAssertEqual(imageStoreSpy.savedImages.map(\.id), [reframed.id])
		XCTAssertTrue(imageStoreSpy.savedOriginals.isEmpty, "The stored main picture is not written again")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "It stays stored as the original")
	}

	func testReframingKeepsTheOriginalAndReplacingThePhotoRemovesIt() async throws {
		let appID = UUID()
		let widgetID = UUID()
		let originalID = UUID()
		let person = person(appPicID: appID, widgetPicID: widgetID, originalPicID: originalID)
		coreDataGatewaySpy.library = [person]
		let reframed = PersonImage(uiImage: UIImage(), crop: .whole)
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(person, app: reframed.id))
		let afterReframe = try await sut.edit(
			person: person,
			with: parameters(appImage: reframed, widgetImage: PersonImage(id: widgetID), originalImage: PersonImage(id: originalID)))
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [appID], "Only the replaced main picture goes")

		imageStoreSpy.deletedImages = []
		let replaced = parameters(
			appImage: PersonImage(uiImage: UIImage()), widgetImage: PersonImage(uiImage: UIImage()),
			originalImage: PersonImage(uiImage: UIImage()))
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(
			edited(afterReframe, app: replaced.appImage?.id, widget: replaced.widgetImage?.id, original: replaced.originalImage?.id))
		_ = try await sut.edit(person: afterReframe, with: replaced)
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [reframed.id, widgetID, originalID], "A new photo replaces all three")
	}

	func testRemovalDeletesEveryStoredFileOnce() async throws {
		let sharedID = UUID()
		let originalID = UUID()
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())
		try await sut.remove(person: person(appPicID: sharedID, widgetPicID: sharedID, originalPicID: originalID))
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [sharedID, originalID])
	}
}

/// The files of every photo on a person's timeline, stored, kept and removed with the photos.
extension CachePersonsGatewayTests {
	private func photo(_ day: Int, original: UUID? = UUID()) -> PersonPhoto {
		PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: original, precision: .day, takenDay: CalendarDay(year: 2022, month: 1, day: day),
			source: .manual, addedAt: Date(timeIntervalSince1970: TimeInterval(day)))
	}

	private func person(timeline: [PersonPhoto], widgetPicID: UUID? = UUID()) -> Person {
		let primary = timeline.last
		var person = person(appPicID: primary?.appPicId, widgetPicID: widgetPicID, originalPicID: primary?.originalPicId)
		person.photos = timeline
		return person
	}

	func testATimelineStoresEachNewPictureAndOriginalOnceBeforeCoreData() async throws {
		let first = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), addedAt: Date())
		let second = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), addedAt: Date())
		let stored = PersonPhotoDraft(photo(1))
		var parameters = parameters(appImage: first.appImage, widgetImage: PersonImage(uiImage: UIImage()), originalImage: first.originalImage)
		parameters.photos = [first, second, stored]
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(Person.createPerson())
		var events = [String]()
		imageStoreSpy.onSave = { events.append("save") }
		coreDataGatewaySpy.onAdd = { events.append("database") }

		_ = try await sut.add(parameters: parameters)

		XCTAssertEqual(events, ["save", "save", "save", "save", "save", "database"])
		XCTAssertEqual(imageStoreSpy.savedImages.map(\.id), [first.appImage.id, try XCTUnwrap(parameters.widgetImage).id, second.appImage.id])
		XCTAssertEqual(imageStoreSpy.savedOriginals.map(\.id), [first, second].compactMap(\.originalImage?.id))
	}

	func testAnAgeNoPhotoCanHaveIsRefusedBeforeAnyFileIsWritten() async {
		for years in [PersonPhoto.maximumAgeYears + 1, -1] {
			let impossible = PersonPhotoDraft(
				id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), precision: .age,
				ageYears: years, source: .manual, addedAt: Date())
			var parameters = parameters(appImage: impossible.appImage, widgetImage: PersonImage(uiImage: UIImage()))
			parameters.photos = [impossible]

			do {
				_ = try await sut.add(parameters: parameters)
				XCTFail("An age of \(years) is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
		}
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty, "No picture is written")
		XCTAssertTrue(imageStoreSpy.savedOriginals.isEmpty, "No original is written")
		XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
	}

	func testADayTheCalendarLacksIsRefusedBeforeAnyFileIsWritten() async {
		let february30 = CalendarDay(year: 2025, month: 2, day: 30)
		let taken = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), precision: .day,
			takenDay: february30, source: .manual, addedAt: Date())
		var recorded = taken
		recorded.takenDay = CalendarDay(year: 2025, month: 2, day: 28)
		recorded.source = .exif
		recorded.exifDay = february30
		let stored = person(timeline: [photo(1)])
		coreDataGatewaySpy.library = [stored]
		for impossible in [taken, recorded] {
			var parameters = parameters(appImage: impossible.appImage, widgetImage: PersonImage(uiImage: UIImage()))
			parameters.photos = [impossible]

			do {
				_ = try await sut.add(parameters: parameters)
				XCTFail("February 30 is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
			do {
				_ = try await sut.edit(person: stored, with: parameters)
				XCTFail("February 30 is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
		}
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty, "No picture is written")
		XCTAssertTrue(imageStoreSpy.savedOriginals.isEmpty, "No original is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing stored is removed")
		XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)
	}

	func testAFailedTimelineSaveRollsBackEveryFileItStored() async {
		let photos = (0..<3).map { _ in
			PersonPhotoDraft(id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), addedAt: Date())
		}
		var parameters = parameters(appImage: nil, widgetImage: nil)
		parameters.photos = photos
		imageStoreSpy.saveErrorAtCall = 5

		do {
			_ = try await sut.add(parameters: parameters)
			XCTFail("Expected image save failure")
		} catch {
			XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
			let stored = imageStoreSpy.savedImages.map(\.id) + imageStoreSpy.savedOriginals.map(\.id)
			XCTAssertEqual(stored.count, 4)
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), stored)
		}
	}

	func testAnEditRemovesOnlyThePhotosTheTimelineNoLongerHas() async throws {
		let shared = UUID()
		let kept = photo(1, original: shared)
		let removed = photo(2)
		let sharing = photo(3, original: shared)
		let person = person(timeline: [kept, removed, sharing])
		coreDataGatewaySpy.library = [person]
		var result = person
		result.photos = [sharing]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(result)
		var parameters = parameters(appImage: PersonImage(id: sharing.appPicId), widgetImage: PersonImage(id: person.widgetPicId))
		parameters.photos = [PersonPhotoDraft(sharing)]

		_ = try await sut.edit(person: person, with: parameters)

		XCTAssertEqual(
			imageStoreSpy.deletedImages.map(\.id), [kept.appPicId, removed.appPicId, try XCTUnwrap(removed.originalPicId)],
			"An original another photo shares stays")
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty)
	}

	func testASinglePhotoEditReplacesThePrimaryPhotoAndKeepsTheOthers() async throws {
		let older = photo(1)
		let primary = photo(2)
		let person = person(timeline: [older, primary])
		coreDataGatewaySpy.library = [person]
		let replaced = parameters(
			appImage: PersonImage(uiImage: UIImage()), widgetImage: PersonImage(id: person.widgetPicId),
			originalImage: PersonImage(uiImage: UIImage()))
		var newPrimary = primary
		newPrimary.id = UUID()
		newPrimary.appPicId = try XCTUnwrap(replaced.appImage?.id)
		newPrimary.originalPicId = replaced.originalImage?.id
		var result = edited(person, app: newPrimary.appPicId, original: newPrimary.originalPicId)
		result.photos = [older, newPrimary]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(result)

		_ = try await sut.edit(person: person, with: replaced)

		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [primary.appPicId, try XCTUnwrap(primary.originalPicId)])
	}

	func testRemovalDeletesEveryTimelineFileOnce() async throws {
		let first = photo(1)
		let second = photo(2, original: nil)
		let person = person(timeline: [first, second])
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())

		try await sut.remove(person: person)

		XCTAssertEqual(
			imageStoreSpy.deletedImages.map(\.id), [second.appPicId, try XCTUnwrap(person.widgetPicId), first.appPicId, try XCTUnwrap(first.originalPicId)])
	}
}

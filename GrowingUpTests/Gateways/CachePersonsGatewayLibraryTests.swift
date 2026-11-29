import XCTest

@testable import Core
@testable import GrowingUp

/// Other people's pictures and changes one at a time: only a picture nobody in the library refers to any more is
/// removed, and a stored picture is never written again.
final class CachePersonsGatewayLibraryTests: XCTestCase {
	private var sut: CachePersonsGateway!
	private let coreDataGatewaySpy = PersonsGatewaySpy()
	private let imageStoreSpy = ImageStoreSpy()

	override func setUp() {
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy)
	}

	private func parameters(appImage: PersonImage?, widgetImage: PersonImage?) -> AddPersonParameters {
		AddPersonParameters(name: "John", dayOfBirth: Date(), timeOfBirth: Date(), appImage: appImage, widgetImage: widgetImage, isOnWidget: false)
	}

	private func person(appPicID: UUID?, widgetPicID: UUID?) -> Person {
		Person(id: UUID(), name: "John", birthday: Date(), appPicId: appPicID, widgetPicId: widgetPicID, isOnWidget: false, createdDate: Date())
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

	func testAPictureAnotherPersonSharesStaysWhenOneIsRemovedOrEdited() async throws {
		let shared = UUID()
		let mia = person(appPicID: UUID(), widgetPicID: shared)
		let leo = person(appPicID: shared, widgetPicID: nil)
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())

		try await sut.remove(person: mia)

		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [mia.appPicId], "Leo still shows the shared picture")

		imageStoreSpy.deletedImages = []
		let replacement = PersonImage(uiImage: UIImage())
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(mia, app: replacement.id, widget: .some(nil)))
		_ = try await sut.edit(person: mia, with: parameters(appImage: replacement, widgetImage: nil))
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [mia.appPicId])
	}

	func testARollbackNeverRemovesAPictureThatWasAlreadyStored() async throws {
		let person = person(appPicID: UUID(), widgetPicID: nil)
		coreDataGatewaySpy.library = [person]
		coreDataGatewaySpy.editPersonResultToBeReturned = .failure(.coreDataSaveFailed)
		let alreadyStored = PersonImage(uiImage: UIImage())
		imageStoreSpy.existingIDs = [alreadyStored.id]
		let fresh = PersonImage(uiImage: UIImage())

		do {
			_ = try await sut.edit(person: person, with: parameters(appImage: alreadyStored, widgetImage: fresh))
			XCTFail("Expected Core Data failure")
		} catch {
			XCTAssertEqual(imageStoreSpy.savedImages.map(\.id), [fresh.id], "A stored picture is never written again")
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [fresh.id], "Only what this save wrote goes")
		}
	}

	func testChangesRunOneAtATime() async throws {
		let mia = person(appPicID: UUID(), widgetPicID: nil)
		let leo = person(appPicID: UUID(), widgetPicID: nil)
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())
		let replacement = PersonImage(uiImage: UIImage())
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(mia, app: replacement.id))
		var events = [String]()
		coreDataGatewaySpy.onFetch = {
			events.append("read")
			// A suspension in the middle of a change, where another one would slip in if they were not serialized.
			await Task.yield()
		}
		coreDataGatewaySpy.onEdit = { events.append("edit") }
		coreDataGatewaySpy.onRemove = { events.append("remove") }
		imageStoreSpy.onSave = { events.append("save") }
		imageStoreSpy.onDelete = { events.append("delete") }

		async let editing: Person = sut.edit(person: mia, with: parameters(appImage: replacement, widgetImage: nil))
		async let removing: Void = sut.remove(person: leo)
		_ = try await (editing, removing)

		let edit = ["read", "save", "edit", "read", "delete"]
		let removal = ["read", "remove", "read", "delete"]
		XCTAssertTrue(events == edit + removal || events == removal + edit, "\(events)")
	}

	func testAStagedOriginalIsStoredFromItsFile() async throws {
		let staged = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).heic")
		try Data("encoded original".utf8).write(to: staged)
		defer { try? FileManager.default.removeItem(at: staged) }
		let original = PersonImage(id: UUID(), uiImage: nil, stagedOriginalURL: staged)
		var parameters = parameters(appImage: PersonImage(uiImage: UIImage()), widgetImage: nil)
		parameters.originalImage = original
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(Person.createPerson())

		_ = try await sut.add(parameters: parameters)

		XCTAssertEqual(imageStoreSpy.savedOriginals.map(\.id), [original.id], "An original held only in its staged file is new too")
		let store = MemoryImageStore()
		try await store.saveOriginal(original)
		XCTAssertEqual(store.files["\(original.id.uuidString).heic"], Data("encoded original".utf8), "Copied as it is, never decoded")
	}
}

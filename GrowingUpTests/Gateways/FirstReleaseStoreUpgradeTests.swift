import CoreData
import XCTest

@testable import Core

/// The first releases (1.0 and 1.0.1) had a model that was later edited in place, so no version in the bundle opens their
/// store: the automatic migration fails for want of `createdDate` (Sentry APPLE-IOS-5).
final class FirstReleaseStoreUpgradeTests: XCTestCase {
	private var directory: URL!
	private var store: URL { directory.appendingPathComponent("GrowingUp.sqlite") }

	override func setUpWithError() throws {
		directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
	}

	override func tearDownWithError() throws {
		try FileManager.default.removeItem(at: directory)
	}

	func testAStoreOfTheFirstReleasesOpensWithItsPeopleInTheirOrder() throws {
		let zed = Date(timeIntervalSince1970: 1_300_000_000)
		let ann = Date(timeIntervalSince1970: 1_400_000_000)
		let picture = UUID().uuidString
		let ids = try [
			addFirstReleasePerson(name: "Zed", birthdate: zed),
			addFirstReleasePerson(name: "Ann", birthdate: ann, appPicId: picture),
			addFirstReleasePerson(name: "Mo", birthdate: nil)
		]

		let automatic = try makeContainer()
		XCTAssertThrowsError(try CoreDataStackImplementation.loadPersistentStores(automatic), "The failure the upgrade is for") {
			let error = $0 as NSError
			XCTAssertEqual(error.code, NSMigrationError)
			let attribute = (error.userInfo[NSUnderlyingErrorKey] as? NSError)?.userInfo["attribute"] as? String
			XCTAssertTrue(["createdDate", "birthdate"].contains(attribute), "A mandatory attribute 1.0 left empty")
		}
		close(automatic)

		let upgradeStart = Date()
		let container = try CoreDataStackImplementation(makeContainer: makeContainer).persistentContainer
		defer { close(container) }
		try container.viewContext.performAndWait {
			let request = CoreDataPerson.fetchRequest()
			request.sortDescriptors = CoreDataPersonsGateway.mosaicOrder
			let people = try container.viewContext.fetch(request)
			XCTAssertEqual(people.map(\.name), ["Zed", "Ann", "Mo"], "The order the first releases showed")
			XCTAssertEqual(people.map(\.id), ids)
			XCTAssertEqual(people.map(\.displayOrder), [0, 0, 0])
			XCTAssertEqual(people.first?.birthdate, zed)
			XCTAssertEqual(people.dropFirst().first?.birthdate, ann)
			XCTAssertGreaterThanOrEqual(try XCTUnwrap(people.last).birthdate, upgradeStart, "A missing birthday becomes today, as 1.0 showed it")
			XCTAssertEqual(people.dropFirst().first?.person.photos.map(\.appPicId.uuidString), [picture], "The picture joins the timeline")
		}
		XCTAssertEqual(
			try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(),
			["GrowingUp.sqlite", "GrowingUp.sqlite-shm", "GrowingUp.sqlite-wal"], "No backup and no leftover upgrade files")
	}

	func testACopyLeftByAnInterruptedUpgradeIsRemoved() throws {
		let staged = directory.appendingPathComponent("GrowingUp-first-release-upgrade.sqlite")
		for suffix in ["", "-wal", "-shm"] {
			try Data("library".utf8).write(to: URL(fileURLWithPath: staged.path + suffix))
		}
		let container = try CoreDataStackImplementation(makeContainer: makeContainer).persistentContainer
		close(container)
		XCTAssertEqual(
			try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(),
			["GrowingUp.sqlite", "GrowingUp.sqlite-shm", "GrowingUp.sqlite-wal"])
	}

	func testEveryOtherStoreIsLeftAlone() throws {
		XCTAssertFalse(try FirstReleaseStoreUpgrade.upgradeIfNeeded(at: store), "No store yet")
		try Data("people".utf8).write(to: store)
		XCTAssertFalse(try FirstReleaseStoreUpgrade.upgradeIfNeeded(at: store), "Not a store: the load reports it")
		XCTAssertEqual(try Data(contentsOf: store), Data("people".utf8))
		XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["GrowingUp.sqlite"], "SQLite never opened it")
		try FileManager.default.removeItem(at: store)

		let first = try PersistentStoreFile.load(model: PersistentStoreFile.model(named: "GrowingUp.mom"), storeURL: store)
		try first.viewContext.performAndWait {
			let person = CoreDataPerson(context: first.viewContext)
			person.birthdate = Date(timeIntervalSince1970: 1_500_000_000)
			try first.viewContext.save()
		}
		try PersistentStoreFile.close(first)
		let before = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: store)
		XCTAssertFalse(try FirstReleaseStoreUpgrade.upgradeIfNeeded(at: store), "A store of a versioned model")
		let after = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: store)
		XCTAssertEqual(after[NSStoreUUIDKey] as? String, before[NSStoreUUIDKey] as? String)
	}

	/// Adds a person as the first releases did, one save each.
	/// - Returns: the person's id.
	private func addFirstReleasePerson(name: String, birthdate: Date?, appPicId: String? = nil) throws -> String {
		let modelURL = try XCTUnwrap(
			Bundle(for: CoreDataPerson.self).url(forResource: FirstReleaseStoreUpgrade.modelName, withExtension: "mom"))
		let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelURL)?.copy() as? NSManagedObjectModel)
		for entity in model.entities { entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self) }
		let entity = try XCTUnwrap(model.entitiesByName["CoreDataPerson"])
		XCTAssertNil(entity.attributesByName["createdDate"])
		XCTAssertEqual(entity.attributesByName["birthdate"]?.isOptional, true)
		let container = try PersistentStoreFile.load(model: model, storeURL: store)
		defer { try? PersistentStoreFile.close(container) }
		let record = NSManagedObject(entity: entity, insertInto: container.viewContext)
		let id = UUID().uuidString
		record.setValue(id, forKey: "id")
		record.setValue(name, forKey: "name")
		record.setValue(birthdate, forKey: "birthdate")
		record.setValue(appPicId, forKey: "appPicId")
		try container.viewContext.save()
		return id
	}

	private func makeContainer() throws -> NSPersistentContainer {
		let container = try NSPersistentContainer(name: "GrowingUp", managedObjectModel: PersistentStoreFile.model())
		container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: store)]
		return container
	}

	private func close(_ container: NSPersistentContainer) {
		try? PersistentStoreFile.close(container)
	}
}

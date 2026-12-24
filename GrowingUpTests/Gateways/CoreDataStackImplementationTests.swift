import CoreData
import XCTest

@testable import Core

final class CoreDataStackImplementationTests: XCTestCase {
	private var directory: URL!
	private var store: URL { directory.appendingPathComponent("GrowingUp.sqlite") }

	override func setUpWithError() throws {
		directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
	}

	override func tearDownWithError() throws {
		try FileManager.default.removeItem(at: directory)
	}

	func testIncompatibleStoreIsPreservedAndReturnedContainerLoadsFreshStore() throws {
		for suffix in ["", "-wal", "-shm"] {
			try Data("saved\(suffix)".utf8).write(to: URL(fileURLWithPath: store.path + suffix))
		}
		let container = try makeContainer()
		var attempts = 0
		let stack = CoreDataStackImplementation(
			makeContainer: { container },
			loadStore: { candidate in
				attempts += 1
				XCTAssertTrue(candidate === container)
				if attempts == 1 {
					throw NSError(domain: NSCocoaErrorDomain, code: NSPersistentStoreIncompatibleVersionHashError)
				}
				try CoreDataStackImplementation.loadPersistentStores(candidate)
			})
		let returned = try stack.persistentContainer
		defer { close(returned) }
		XCTAssertTrue(returned === container)
		XCTAssertEqual(returned.persistentStoreCoordinator.persistentStores.count, 1)
		XCTAssertTrue(try stack.persistentContainer === returned)
		XCTAssertEqual(attempts, 2)
		let backup = try XCTUnwrap(
			FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
				.first { $0.lastPathComponent.contains(".backup-") })
		for suffix in ["", "-wal", "-shm"] {
			XCTAssertEqual(try Data(contentsOf: backup.appendingPathComponent(store.lastPathComponent + suffix)), Data("saved\(suffix)".utf8))
		}
		try returned.viewContext.performAndWait {
			XCTAssertEqual(try returned.viewContext.count(for: CoreDataPerson.fetchRequest()), 0)
		}
	}

	func testNonModelLoadFailuresReachCallerWithoutChangingAnyFiles() throws {
		try Data("people".utf8).write(to: store)
		for suffix in ["-wal", "-shm"] {
			try Data(suffix.utf8).write(to: URL(fileURLWithPath: store.path + suffix))
		}
		for code in [NSFileReadNoPermissionError, NSFileWriteNoPermissionError, NSPersistentStoreOpenError, NSMigrationError] {
			let expected = NSError(domain: NSCocoaErrorDomain, code: code)
			var attempts = 0
			let stack = CoreDataStackImplementation(makeContainer: self.makeContainer) { _ in
				attempts += 1
				throw expected
			}
			XCTAssertThrowsError(try stack.persistentContainer) { XCTAssertEqual($0 as NSError, expected) }
			XCTAssertEqual(attempts, 1)
			XCTAssertEqual(
				try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(),
				["GrowingUp.sqlite", "GrowingUp.sqlite-shm", "GrowingUp.sqlite-wal"])
			XCTAssertEqual(try Data(contentsOf: store), Data("people".utf8))
			for suffix in ["-wal", "-shm"] {
				XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: store.path + suffix)), Data(suffix.utf8))
			}
		}
	}

	func testTransientFailureCanBeRetriedAndMigrationIsExplicitlyEnabled() throws {
		let container = try makeContainer()
		let description = try XCTUnwrap(container.persistentStoreDescriptions.first)
		description.shouldMigrateStoreAutomatically = false
		description.shouldInferMappingModelAutomatically = false
		var attempts = 0
		let stack = CoreDataStackImplementation(
			makeContainer: { container },
			loadStore: { candidate in
				attempts += 1
				if attempts == 1 { throw CocoaError(.fileReadNoPermission) }
				try CoreDataStackImplementation.loadPersistentStores(candidate)
			})
		XCTAssertThrowsError(try stack.persistentContainer)
		let returned = try stack.persistentContainer
		defer { close(returned) }
		XCTAssertTrue(description.shouldMigrateStoreAutomatically)
		XCTAssertTrue(description.shouldInferMappingModelAutomatically)
		XCTAssertFalse(description.shouldAddStoreAsynchronously)
		XCTAssertEqual(attempts, 2)
	}

	func testFailedFreshLoadThrowsAfterOneRetryAndKeepsBackup() throws {
		try Data("people".utf8).write(to: store)
		var attempts = 0
		let stack = CoreDataStackImplementation(makeContainer: self.makeContainer) { _ in
			attempts += 1
			throw NSError(domain: NSCocoaErrorDomain, code: NSMigrationMissingSourceModelError)
		}
		XCTAssertThrowsError(try stack.persistentContainer)
		XCTAssertEqual(attempts, 2)
		let backup = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
		XCTAssertEqual(try Data(contentsOf: backup.appendingPathComponent(store.lastPathComponent)), Data("people".utf8))
	}

	func testBackupFailureDoesNotAttemptFreshLoad() throws {
		var attempts = 0
		let stack = CoreDataStackImplementation(makeContainer: self.makeContainer) { _ in
			attempts += 1
			throw NSError(domain: NSCocoaErrorDomain, code: NSMigrationMissingSourceModelError)
		}
		XCTAssertThrowsError(try stack.persistentContainer)
		XCTAssertEqual(attempts, 1)
		XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
	}

	func testPendingRecoveryCompletesBeforeFirstLoad() throws {
		let backup = directory.appendingPathComponent("GrowingUp.sqlite.backup-interrupted", isDirectory: true)
		try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: false)
		try Data("people".utf8).write(to: store)
		try Data("committed WAL".utf8).write(to: backup.appendingPathComponent("GrowingUp.sqlite-wal"))
		try Data(backup.lastPathComponent.utf8).write(to: store.appendingPathExtension("recovery"), options: .atomic)
		var attempts = 0
		let stack = CoreDataStackImplementation(makeContainer: self.makeContainer) { candidate in
			attempts += 1
			XCTAssertFalse(FileManager.default.fileExists(atPath: self.store.path))
			XCTAssertFalse(FileManager.default.fileExists(atPath: self.store.appendingPathExtension("recovery").path))
			XCTAssertEqual(try Data(contentsOf: backup.appendingPathComponent("GrowingUp.sqlite")), Data("people".utf8))
			XCTAssertEqual(try Data(contentsOf: backup.appendingPathComponent("GrowingUp.sqlite-wal")), Data("committed WAL".utf8))
			try CoreDataStackImplementation.loadPersistentStores(candidate)
		}
		let returned = try stack.persistentContainer
		defer { close(returned) }
		XCTAssertEqual(attempts, 1)
		XCTAssertEqual(returned.persistentStoreCoordinator.persistentStores.count, 1)
	}

	func testFailedPictureConversionIsNotCachedAndRetries() throws {
		let model = try XCTUnwrap(makeContainer().managedObjectModel.copy() as? NSManagedObjectModel)
		try writeStore(with: model, name: "Legacy", birthdate: Date(), appPicId: UUID().uuidString)
		var attempts = 0
		let stack = CoreDataStackImplementation(makeContainer: makeContainer) { candidate in
			attempts += 1
			// A read-only store fails the conversion's save.
			candidate.persistentStoreDescriptions[0].isReadOnly = attempts == 1
			try CoreDataStackImplementation.loadPersistentStores(candidate)
		}
		XCTAssertThrowsError(try stack.persistentContainer)
		let container = try stack.persistentContainer
		defer { close(container) }
		XCTAssertEqual(attempts, 2)
		try container.viewContext.performAndWait {
			XCTAssertEqual(try container.viewContext.count(for: CoreDataPersonPhoto.fetchRequest()), 1)
		}
	}

	/// Every model version that shipped stays in the bundle: a store of each opens with the current model through
	/// migration, keeps its people, and never takes the recovery path that sets a store aside.
	func testEveryShippedModelVersionMigratesWithoutRecovery() throws {
		let bundle = try XCTUnwrap(Bundle(for: CoreDataPerson.self).url(forResource: "GrowingUp", withExtension: "momd"))
		let versions = try FileManager.default.contentsOfDirectory(at: bundle, includingPropertiesForKeys: nil)
			.filter { $0.pathExtension == "mom" }
		XCTAssertEqual(
			Set(versions.map { $0.deletingPathExtension().lastPathComponent }),
			["GrowingUp", "GrowingUpSixPeople", "GrowingUpCelebrations", "GrowingUpDisplayOrder", "GrowingUpOriginalPhotos", "GrowingUpPhotoTimeline"],
			"A new model version needs to join this test")
		for version in versions {
			try FileManager.default.removeItem(at: directory)
			try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
			let birthdate = Date(timeIntervalSince1970: 1_500_000_000)
			try writeStore(with: XCTUnwrap(NSManagedObjectModel(contentsOf: version)), name: version.lastPathComponent, birthdate: birthdate)
			var attempts = 0
			let stack = CoreDataStackImplementation(makeContainer: makeContainer) { candidate in
				attempts += 1
				try CoreDataStackImplementation.loadPersistentStores(candidate)
			}
			let container = try stack.persistentContainer
			defer { close(container) }
			XCTAssertEqual(attempts, 1, version.lastPathComponent)
			try container.viewContext.performAndWait {
				let people = try container.viewContext.fetch(CoreDataPerson.fetchRequest())
				XCTAssertEqual(people.map(\.name), [version.lastPathComponent])
				XCTAssertEqual(people.first?.birthdate, birthdate)
			}
			XCTAssertFalse(
				try FileManager.default.contentsOfDirectory(atPath: directory.path).contains { $0.contains(".backup-") },
				version.lastPathComponent)
		}
	}

	func testPerformPassesCoreErrorsOnAndWrapsOthers() async throws {
		let stack = InMemoryCoreDataStack()
		do {
			try await stack.perform { _ in throw CoreError.missingValue }
			XCTFail("The error of the work must reach the caller")
		} catch {
			XCTAssertEqual(error as? CoreError, .missingValue)
		}
		do {
			try await stack.perform { _ in throw CocoaError(.fileWriteOutOfSpace) }
			XCTFail("The error of the work must reach the caller")
		} catch {
			let wrapped = try XCTUnwrap(error as? CoreError)
			XCTAssertEqual(wrapped.underlyingDomain, NSCocoaErrorDomain)
			XCTAssertEqual(wrapped.underlyingCode, CocoaError.fileWriteOutOfSpace.rawValue)
		}
	}

	func testPerformThrowsALoadFailureUnchangedWithoutRunningTheWork() async {
		let expected = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError)
		let stack = CoreDataStackImplementation(makeContainer: { throw expected })
		do {
			try await stack.perform { _ in XCTFail("There is no store to work on") }
			XCTFail("The load failure must reach the caller")
		} catch {
			XCTAssertEqual(error as NSError, expected)
		}
	}

	func testPerformHoldsTheLockOnlyWhileTheWorkRuns() async throws {
		let stack = InMemoryCoreDataStack()
		let lock = NSLock()
		let wasFree = try await stack.perform(holding: lock) { _ in
			let isFree = lock.try()
			if isFree { lock.unlock() }
			return isFree
		}
		XCTAssertFalse(wasFree)
		do {
			try await stack.perform(holding: lock) { _ in throw CoreError.missingValue }
			XCTFail("The error of the work must reach the caller")
		} catch {
			XCTAssertEqual(error as? CoreError, .missingValue)
		}
		XCTAssertTrue(becomesFree(lock), "A failure must not keep the lock")
	}

	/// Waits a little, as the caller may hear of the result a moment before the lock is released.
	private func becomesFree(_ lock: NSLock) -> Bool {
		guard lock.lock(before: Date(timeIntervalSinceNow: 5)) else { return false }
		lock.unlock()
		return true
	}

	/// Saves one person, named `name`, in a store of the earlier `model`, filling every required attribute it has.
	private func writeStore(with model: NSManagedObjectModel, name: String, birthdate: Date, appPicId: String? = nil) throws {
		// The current classes may name attributes the earlier model lacks; plain objects only set what it has.
		for entity in model.entities { entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self) }
		let container = NSPersistentContainer(name: "GrowingUp", managedObjectModel: model)
		container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: store)]
		try CoreDataStackImplementation.loadPersistentStores(container)
		defer { close(container) }
		let context = container.viewContext
		let entity = try XCTUnwrap(model.entitiesByName["CoreDataPerson"])
		let person = NSManagedObject(entity: entity, insertInto: context)
		person.setValue(name, forKey: "name")
		person.setValue(birthdate, forKey: "birthdate")
		person.setValue(Date(), forKey: "createdDate")
		person.setValue(UUID().uuidString, forKey: "id")
		if let appPicId { person.setValue(appPicId, forKey: "appPicId") }
		try context.save()
	}

	private func makeContainer() throws -> NSPersistentContainer {
		let modelURL = try XCTUnwrap(Bundle(for: CoreDataPerson.self).url(forResource: "GrowingUp", withExtension: "momd"))
		let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelURL))
		let container = NSPersistentContainer(name: "GrowingUp", managedObjectModel: model)
		container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: store)]
		return container
	}

	private func close(_ container: NSPersistentContainer) {
		for store in container.persistentStoreCoordinator.persistentStores {
			try? container.persistentStoreCoordinator.remove(store)
		}
	}
}

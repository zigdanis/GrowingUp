import CoreData
import Foundation

/// Brings a store from the App Store's first releases (1.0 and 1.0.1, 2019) up to the first versioned model.
///
/// Those releases kept people in a model that was later edited in place instead of versioned: `birthdate` was optional and
/// `createdDate` did not exist. No version in `GrowingUp.momd` matches such a store, so Core Data infers a migration from
/// the model the store carries, and that migration fails (`NSMigrationError`, "missing attribute values on mandatory
/// destination attribute"), because nothing can fill the required `createdDate`. The store stays in place and the library
/// never opens. This upgrade fills what the first versioned model requires; the usual lightweight migrations take the
/// store on from there.
enum FirstReleaseStoreUpgrade {
	/// `GrowingUpFirstRelease.mom`: the model of the first releases, as they shipped.
	static let modelName = "GrowingUpFirstRelease"
	/// The first version in `GrowingUp.momd`.
	static let destinationVersion = "GrowingUp"

	/// Upgrades the store at `url` when it was made by the first releases. Any other store, and a store whose metadata cannot
	/// be read, is left as it is. The store is replaced only after the whole library has been copied into the new model, so a
	/// failure leaves it untouched. Call it only after a migration failed: reading the metadata opens the file with SQLite.
	/// - Returns: whether the store was upgraded.
	@discardableResult
	static func upgradeIfNeeded(at url: URL, bundle: Bundle = Bundle(for: CoreDataPerson.self), now: Date = Date()) throws -> Bool {
		guard isSQLiteDatabase(at: url),
			let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
		else { return false }
		let source = try model(at: bundle.url(forResource: modelName, withExtension: "mom"))
		guard source.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) else { return false }
		let destination = try model(
			at: bundle.url(forResource: "GrowingUp", withExtension: "momd")?.appendingPathComponent("\(destinationVersion).mom"))

		let manager = NSMigrationManager(sourceModel: source, destinationModel: destination)
		manager.userInfo = [FirstReleasePersonMigrationPolicy.nowKey: now]
		let upgraded = stagedStore(next: url)
		try removeStoreFiles(at: upgraded)
		defer { try? removeStoreFiles(at: upgraded) }
		try manager.migrateStore(
			from: url, type: .sqlite, mapping: mapping(from: source, to: destination), to: upgraded, type: .sqlite)
		try NSPersistentStoreCoordinator(managedObjectModel: destination)
			.replacePersistentStore(at: url, withPersistentStoreFrom: upgraded, type: .sqlite)
		return true
	}

	/// Removes the copy an upgrade interrupted after replacing the store left behind, so no second library lingers.
	static func removeStagedStore(next url: URL) throws {
		try removeStoreFiles(at: stagedStore(next: url))
	}

	/// Whether the file starts with SQLite's header. Anything else is left unopened: SQLite would create or rewrite the
	/// `-shm` file beside it.
	private static func isSQLiteDatabase(at url: URL) -> Bool {
		guard let file = try? FileHandle(forReadingFrom: url) else { return false }
		defer { try? file.close() }
		return (try? file.read(upToCount: 16)) == Data("SQLite format 3\0".utf8)
	}

	private static func stagedStore(next url: URL) -> URL {
		url.deletingLastPathComponent().appendingPathComponent("GrowingUp-first-release-upgrade.sqlite")
	}

	/// A copy of the model whose entities are plain `NSManagedObject`s: today's classes declare attributes these old models
	/// lack, and the upgrade needs none of their behaviour. The class name is not part of the version hashes.
	private static func model(at url: URL?) throws -> NSManagedObjectModel {
		guard let url, let model = NSManagedObjectModel(contentsOf: url)?.copy() as? NSManagedObjectModel else {
			throw CoreError.coreDataInit
		}
		for entity in model.entities {
			entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
		}
		return model
	}

	/// The inferred mapping with `FirstReleasePersonMigrationPolicy` filling the required values. The mapping goes into a
	/// new model under its own names: Core Data recognises an inferred mapping by them and runs it as an in-place SQLite
	/// migration, which never calls the policy and fails exactly like the automatic one.
	private static func mapping(from source: NSManagedObjectModel, to destination: NSManagedObjectModel) throws -> NSMappingModel {
		let inferred = try NSMappingModel.inferredMappingModel(forSourceModel: source, destinationModel: destination)
		for entityMapping in inferred.entityMappings {
			entityMapping.name = "FirstRelease\(entityMapping.destinationEntityName ?? "")"
			if entityMapping.destinationEntityName == "CoreDataPerson" {
				entityMapping.entityMigrationPolicyClassName = NSStringFromClass(FirstReleasePersonMigrationPolicy.self)
			}
		}
		let mapping = NSMappingModel()
		mapping.entityMappings = inferred.entityMappings
		return mapping
	}

	private static func removeStoreFiles(at url: URL) throws {
		for suffix in ["", "-wal", "-shm"] {
			let file = URL(fileURLWithPath: url.path + suffix)
			if FileManager.default.fileExists(atPath: file.path) {
				try FileManager.default.removeItem(at: file)
			}
		}
	}
}

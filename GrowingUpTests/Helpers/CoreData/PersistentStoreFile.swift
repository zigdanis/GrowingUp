import CoreData
import Foundation

@testable import Core

/// Opens and closes a SQLite store file with any version of the app's model, as an upgrade test needs.
enum PersistentStoreFile {
	/// The store at `storeURL` opened with `model`, migrated lightweight as the app's own stack does.
	static func load(model: NSManagedObjectModel, storeURL: URL) throws -> NSPersistentContainer {
		let container = NSPersistentContainer(name: "GrowingUp", managedObjectModel: model)
		let description = NSPersistentStoreDescription(url: storeURL)
		description.shouldAddStoreAsynchronously = false
		container.persistentStoreDescriptions = [description]
		let stack = CoreDataStackImplementation(makeContainer: { container })
		return try stack.persistentContainer
	}

	/// Lets go of the store, so it can be opened again with another model.
	static func close(_ container: NSPersistentContainer) throws {
		container.viewContext.performAndWait { container.viewContext.reset() }
		for store in container.persistentStoreCoordinator.persistentStores {
			try container.persistentStoreCoordinator.remove(store)
		}
	}

	/// The model version `name` of the app's model, such as `GrowingUpOriginalPhotos.mom`, or the current one without.
	static func model(named name: String? = nil) throws -> NSManagedObjectModel {
		guard let modelURL = Bundle(identifier: Constants.bundleIdentifier)?.url(forResource: "GrowingUp", withExtension: "momd"),
			let model = NSManagedObjectModel(contentsOf: name.map { modelURL.appendingPathComponent($0) } ?? modelURL)
		else { throw CoreError.missingValue }
		return model
	}
}

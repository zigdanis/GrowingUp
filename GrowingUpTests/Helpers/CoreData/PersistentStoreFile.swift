import CoreData
import Foundation

@testable import Core

enum PersistentStoreFile {
	static func load(model: NSManagedObjectModel, storeURL: URL) throws -> NSPersistentContainer {
		let container = NSPersistentContainer(name: "GrowingUp", managedObjectModel: model)
		let description = NSPersistentStoreDescription(url: storeURL)
		description.shouldAddStoreAsynchronously = false
		container.persistentStoreDescriptions = [description]
		try CoreDataStackImplementation.loadPersistentStores(container)
		return container
	}

	static func close(_ container: NSPersistentContainer) throws {
		container.viewContext.performAndWait { container.viewContext.reset() }
		for store in container.persistentStoreCoordinator.persistentStores {
			try container.persistentStoreCoordinator.remove(store)
		}
	}

	static func model(named name: String? = nil) throws -> NSManagedObjectModel {
		guard let modelURL = Bundle(identifier: Constants.bundleIdentifier)?.url(forResource: "GrowingUp", withExtension: "momd"),
			let model = NSManagedObjectModel(contentsOf: name.map { modelURL.appendingPathComponent($0) } ?? modelURL)
		else { throw CoreError.missingValue }
		return model
	}
}

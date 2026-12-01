import CoreData
import Foundation

/// The entity and property names of every model the store has had. A Core Data failure names where it happened with them,
/// and a report may repeat such a name only when it is one of these: then it is the app's own vocabulary, never a value.
public enum StoreSchemaNames {
	public static let all: Set<String> = {
		let bundle = Bundle(for: CoreDataPerson.self)
		let versions = bundle.urls(forResourcesWithExtension: "mom", subdirectory: "GrowingUp.momd") ?? []
		let firstRelease = bundle.url(forResource: FirstReleaseStoreUpgrade.modelName, withExtension: "mom")
		let models = (versions + [firstRelease].compactMap { $0 }).compactMap(NSManagedObjectModel.init(contentsOf:))
		return Set(models.flatMap(\.entities).flatMap { [$0.name].compactMap { $0 } + $0.propertiesByName.keys })
	}()
}

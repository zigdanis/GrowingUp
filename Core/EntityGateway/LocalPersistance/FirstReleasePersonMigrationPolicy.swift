import CoreData
import Foundation

/// Fills what the first versioned model requires of a person from the first releases.
///
/// `createdDate` orders people who were never reordered. The first releases fetched people without sorting, so SQLite showed
/// them by row number, the order they were added in; each gets the upgrade time plus one second per person added before
/// them. A missing `birthdate` becomes the upgrade time, the day those releases showed for it.
@objc(FirstReleasePersonMigrationPolicy)
final class FirstReleasePersonMigrationPolicy: NSEntityMigrationPolicy {
	/// The upgrade time, in the migration manager's `userInfo`.
	static let nowKey = "now"

	/// Each person's place among the people of the first releases, by row number.
	private var ranks: [NSManagedObjectID: Int] = [:]

	override func begin(_ mapping: NSEntityMapping, with manager: NSMigrationManager) throws {
		try super.begin(mapping, with: manager)
		let request = NSFetchRequest<NSManagedObjectID>(entityName: mapping.sourceEntityName ?? "")
		request.resultType = .managedObjectIDResultType
		let people = try manager.sourceContext.fetch(request).sorted { Self.rowNumber(of: $0) < Self.rowNumber(of: $1) }
		ranks = Dictionary(uniqueKeysWithValues: people.enumerated().map { ($1, $0) })
	}

	override func createDestinationInstances(
		forSource source: NSManagedObject, in mapping: NSEntityMapping, manager: NSMigrationManager
	) throws {
		try super.createDestinationInstances(forSource: source, in: mapping, manager: manager)
		let now = manager.userInfo?[Self.nowKey] as? Date ?? Date()
		let rank = ranks[source.objectID] ?? ranks.count
		for person in manager.destinationInstances(forEntityMappingName: mapping.name, sourceInstances: [source]) {
			if person.value(forKey: "birthdate") == nil {
				person.setValue(now, forKey: "birthdate")
			}
			person.setValue(now.addingTimeInterval(TimeInterval(rank)), forKey: "createdDate")
		}
	}

	/// The SQLite row number of a saved record: the last component of its URI, `p` and the number.
	private static func rowNumber(of objectID: NSManagedObjectID) -> Int {
		Int(objectID.uriRepresentation().lastPathComponent.dropFirst()) ?? .max
	}
}

//
//  CoreDataPersonsGateway.swift
//  GrowingUp
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import CoreData
import Foundation

public class CoreDataPersonsGateway: PersonsGateway {

	/// The mosaic order: by `displayOrder`, and people never reordered, who share 0, by `createdDate`.
	static let mosaicOrder = [
		NSSortDescriptor(key: #keyPath(CoreDataPerson.displayOrder), ascending: true),
		NSSortDescriptor(key: #keyPath(CoreDataPerson.createdDate), ascending: true)
	]

	/// Keeps a new person's place at the end and a reordering from interleaving: each reads the stored order and then
	/// saves, so one must finish before the other starts. A restore from a backup takes it too, and so does pinning, which
	/// counts the pinned people a new person may join.
	static let orderLock = NSLock()

	let coreDataStack: CoreDataStack

	public init(coreDataStack: CoreDataStack) {
		self.coreDataStack = coreDataStack
	}

	public func add(parameters: AddPersonParameters) async throws -> Person {
		try await coreDataStack.perform(holding: Self.orderLock) { context in
			// Read before the insert, so the new person's own default order is not counted.
			let lastOrder = try Self.lastDisplayOrder(in: context)
			guard let person = context.addEntity(withType: CoreDataPerson.self) else { throw CoreError.coreDataAddFailed }
			do {
				person.populate(with: parameters)
				// A new person joins the end of the mosaic, after any reordered people.
				person.displayOrder = lastOrder + 1
				person.accessToWidget =
					parameters.isOnWidget
					? try AccessToWidget.sharedInstance(in: context) : nil
				try context.save()
				return person.person
			} catch {
				context.delete(person)
				throw error
			}
		}
	}

	public func fetchPersons() async throws -> [Person] {
		let persons = try await coreDataStack.perform { context in
			let request: NSFetchRequest<CoreDataPerson> = CoreDataPerson.fetchRequest()
			request.sortDescriptors = Self.mosaicOrder
			return try context.fetch(request).map(\.person)
		}
		try Task.checkCancellation()
		return persons
	}

	public func fetchWidgetPersons() async throws -> [Person] {
		let persons = try await coreDataStack.perform { context in
			guard let persons = try AccessToWidget.sharedInstance(in: context).widgetPersons else {
				throw CoreError.missingValue
			}
			return persons.map(\.person).sorted()
		}
		try Task.checkCancellation()
		return persons
	}

	public func edit(person: Person, with parameters: AddPersonParameters) async throws -> Person {
		try await coreDataStack.perform { context in
			let storedPerson = try Self.storedPerson(person.id, in: context)
			storedPerson.populate(with: parameters)
			// The editor sends its switch with every save; only a change moves the person, so a pin from the
			// "On widget" sheet during the save stays.
			if parameters.isOnWidget != person.isOnWidget {
				try Self.setOnWidget(parameters.isOnWidget, storedPerson, in: context)
			}
			try context.save()
			return storedPerson.person
		}
	}

	public func reorder(_ ids: [UUID]) async throws {
		try await coreDataStack.perform(holding: Self.orderLock) { context in
			let request: NSFetchRequest<CoreDataPerson> = CoreDataPerson.fetchRequest()
			request.sortDescriptors = Self.mosaicOrder
			let storedPeople = try context.fetch(request)
			let peopleByID = Dictionary(storedPeople.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
			let listed = try ids.map { id in
				guard let person = peopleByID[id.uuidString] else { throw CoreError.coreDataFetchFailed }
				return person
			}
			let listedIDs = Set(ids.map(\.uuidString))
			let unlisted = storedPeople.filter { !listedIDs.contains($0.id ?? "") }
			for (index, person) in (listed + unlisted).enumerated() {
				person.displayOrder = Int64(index + 1)
			}
			try context.save()
		}
	}

	public func setOnWidget(_ isOnWidget: Bool, personID: UUID) async throws -> Person {
		try await coreDataStack.perform(holding: Self.orderLock) { context in
			let storedPerson = try Self.storedPerson(personID, in: context)
			try Self.setOnWidget(isOnWidget, storedPerson, in: context)
			try context.save()
			return storedPerson.person
		}
	}

	public func remove(person: Person) async throws {
		try await coreDataStack.perform { context in
			context.delete(try Self.storedPerson(person.id, in: context))
			try context.save()
		}
	}

	private static func storedPerson(_ id: UUID, in context: NSManagedObjectContext) throws -> CoreDataPerson {
		let request: NSFetchRequest<CoreDataPerson> = CoreDataPerson.fetchRequest()
		request.predicate = NSPredicate(format: "%K == %@", #keyPath(CoreDataPerson.id), id.uuidString)
		guard let person = try context.fetch(request).first else { throw CoreError.coreDataFetchFailed }
		return person
	}

	/// Puts `person` on the widgets, unless others fill them already, or takes them off.
	private static func setOnWidget(_ isOnWidget: Bool, _ person: CoreDataPerson, in context: NSManagedObjectContext) throws {
		let widget = try AccessToWidget.sharedInstance(in: context)
		// Counted here, as the widgets may have filled since the caller's screen counted them.
		if isOnWidget, person.accessToWidget == nil, (widget.widgetPersons?.count ?? 0) >= Constants.widgetPeopleLimit {
			throw CoreError.widgetPeopleLimitReached
		}
		person.accessToWidget = isOnWidget ? widget : nil
	}

	/// The highest stored `displayOrder`, or 0 without people.
	static func lastDisplayOrder(in context: NSManagedObjectContext) throws -> Int64 {
		let request: NSFetchRequest<CoreDataPerson> = CoreDataPerson.fetchRequest()
		request.sortDescriptors = [NSSortDescriptor(key: #keyPath(CoreDataPerson.displayOrder), ascending: false)]
		request.fetchLimit = 1
		return try context.fetch(request).first?.displayOrder ?? 0
	}
}

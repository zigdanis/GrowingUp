//
//  InMempryCoreDataStack.swift
//  GrowingUpTests
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import CoreData
import Foundation

@testable import Core
@testable import GrowingUp

class InMemoryCoreDataStack: CoreDataStack {

	lazy var persistentContainer: NSPersistentContainer = {
		let coreBundle = Bundle(identifier: "pro.ziganshin.Core")!
		let modelURL = coreBundle.url(forResource: "GrowingUp", withExtension: "momd")!
		let model = NSManagedObjectModel(contentsOf: modelURL)!
		let container = NSPersistentContainer(name: "GrowingUp", managedObjectModel: model)
		let persistentStoreDescription = NSPersistentStoreDescription()
		persistentStoreDescription.type = NSInMemoryStoreType

		container.persistentStoreDescriptions = [persistentStoreDescription]
		container.loadPersistentStores(completionHandler: { (_, error) in
			if let error = error as NSError? {
				fatalError("Unresolved error \(error), \(error.userInfo)")
			}
		})
		return container
	}()
}

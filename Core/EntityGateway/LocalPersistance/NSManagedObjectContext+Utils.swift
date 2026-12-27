//
//  NSManagedObjectContext+Utils.swift
//  GrowingUp
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import CoreData
import Foundation

extension NSManagedObjectContext {
	public func addEntity<T: NSManagedObject>(withType type: T.Type) -> T? {
		let entityName = T.description()

		guard let entity = NSEntityDescription.entity(forEntityName: entityName, in: self) else {
			return nil
		}

		let record = T(entity: entity, insertInto: self)

		return record
	}
}

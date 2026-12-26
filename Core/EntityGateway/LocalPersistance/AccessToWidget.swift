//
//  AccessToWidget.swift
//  Core
//
//  Created by zigdanis on 27/10/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//
//

import CoreData
import Foundation

@objc(AccessToWidget)
public class AccessToWidget: NSManagedObject {

}

extension AccessToWidget {

	@nonobjc
	public class func fetchRequest() -> NSFetchRequest<AccessToWidget> {
		return NSFetchRequest<AccessToWidget>(entityName: "AccessToWidget")
	}

	@NSManaged public var widgetPersons: Set<CoreDataPerson>?

	public class func sharedInstance(in context: NSManagedObjectContext) throws -> AccessToWidget {
		let request: NSFetchRequest<AccessToWidget> = fetchRequest()
		if let shared = try context.fetch(request).first { return shared }
		guard let shared = context.addEntity(withType: AccessToWidget.self) else { throw CoreError.missingValue }
		return shared
	}
}

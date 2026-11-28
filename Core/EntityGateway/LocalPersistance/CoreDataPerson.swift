//
//  CoreDataPerson.swift
//  GrowingUp
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import CoreData
import Foundation

@objc(CoreDataPerson)
public class CoreDataPerson: NSManagedObject {
	@NSManaged public var appPicId: String?
	@NSManaged public var birthdate: Date
	@NSManaged public var id: String?
	@NSManaged public var name: String?
	@NSManaged public var widgetPicId: String?
	@NSManaged public var originalPicId: String?
	/// `PhotoCrop.storedValue` of the main picture's region of the original.
	@NSManaged public var appPicCrop: String?
	/// `PhotoCrop.storedValue` of the widget picture's region of the original.
	@NSManaged public var widgetPicCrop: String?
	@NSManaged public var createdDate: Date
	@NSManaged public var celebratesBirthdays: Bool
	@NSManaged public var displayOrder: Int64
	@NSManaged public var accessToWidget: AccessToWidget?
	@NSManaged public var photos: Set<CoreDataPersonPhoto>?
}

extension CoreDataPerson {

	public var isOnWidget: Bool {
		return accessToWidget != nil
	}

	public override func awakeFromInsert() {
		super.awakeFromInsert()
		self.createdDate = Date()
		self.id = UUID().uuidString
	}

	@nonobjc
	public class func fetchRequest() -> NSFetchRequest<CoreDataPerson> {
		return NSFetchRequest<CoreDataPerson>(entityName: "CoreDataPerson")
	}

	public var person: Person {
		return Person(
			id: UUID(string: id) ?? UUID(),
			name: name ?? "",
			birthday: birthdate,
			appPicId: UUID(string: appPicId),
			widgetPicId: UUID(string: widgetPicId),
			isOnWidget: isOnWidget,
			createdDate: createdDate,
			celebratesBirthdays: celebratesBirthdays,
			displayOrder: Int(displayOrder),
			originalPicId: UUID(string: originalPicId),
			appPicCrop: PhotoCrop(storedValue: appPicCrop),
			widgetPicCrop: PhotoCrop(storedValue: widgetPicCrop),
			photos: storedPhotos)
	}

	/// The photos of the timeline, by when they were added. A person saved before photos had a timeline has no records
	/// yet, and their one picture reads as an undated photo; their first save writes it.
	private var storedPhotos: [PersonPhoto] {
		let records = (photos ?? []).compactMap(\.photo)
		guard records.isEmpty else {
			return records.sorted { ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString) }
		}
		guard let legacyPicId = UUID(string: appPicId) else { return [] }
		return [
			PersonPhoto.legacy(
				appPicId: legacyPicId, originalPicId: UUID(string: originalPicId), appPicCrop: PhotoCrop(storedValue: appPicCrop),
				addedAt: createdDate)
		]
	}

	/// Saves `parameters`, with the photo timeline they give over the photos stored so far; the main picture, its
	/// original and its region are those of the primary photo, which the widget and older readers show.
	public func populate(with parameters: AddPersonParameters, now: Date = Date(), calendar: Calendar = .current) {
		let timeline = Self.unique(parameters.timelineDrafts(replacing: storedPhotos, now: now, calendar: calendar).map(\.photo))
		name = parameters.name
		birthdate = parameters.combinedDate()
		widgetPicId = parameters.widgetImage?.id.uuidString
		widgetPicCrop = parameters.widgetImage?.crop?.storedValue
		celebratesBirthdays = parameters.celebratesBirthdays
		replacePhotos(with: timeline)
		let primary = PersonPhoto.primary(
			of: timeline, birthday: CalendarDay(date: birthdate, calendar: calendar), today: .today(now: now, calendar: calendar),
			calendar: calendar)
		appPicId = primary?.appPicId.uuidString
		originalPicId = primary?.originalPicId?.uuidString
		appPicCrop = primary?.appPicCrop?.storedValue
	}

	/// Makes the photo records `timeline`: a record keeps its place by identity, and records of photos gone are deleted.
	private func replacePhotos(with timeline: [PersonPhoto]) {
		guard let context = managedObjectContext else { return }
		var unused = photos ?? []
		for photo in timeline {
			let kept = unused.first { $0.id == photo.id.uuidString }
			if let kept { unused.remove(kept) }
			guard let record = kept ?? context.addEntity(withType: CoreDataPersonPhoto.self) else { continue }
			record.populate(with: photo)
			record.person = self
		}
		for record in unused {
			context.delete(record)
		}
	}

	/// `photos` with each identity once, the first kept.
	private static func unique(_ photos: [PersonPhoto]) -> [PersonPhoto] {
		var seen = Set<UUID>()
		return photos.filter { seen.insert($0.id).inserted }
	}

}

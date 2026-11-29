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

	/// The photo records, each identity once, by when they were added.
	private var storedPhotos: [PersonPhoto] {
		let records = (photos ?? []).compactMap(\.photo).sorted { ($0.addedAt, $0.id.uuidString) < ($1.addedAt, $1.id.uuidString) }
		return PersonPhoto.kept(records)
	}

	/// Saves `parameters` with the timeline they give over the stored photos, and the primary photo's pictures as the
	/// main ones.
	public func populate(with parameters: AddPersonParameters, now: Date = Date()) {
		name = parameters.name
		birthdate = parameters.combinedDate()
		widgetPicId = parameters.widgetImage?.id.uuidString
		widgetPicCrop = parameters.widgetImage?.crop?.storedValue
		celebratesBirthdays = parameters.celebratesBirthdays
		let timeline = PersonPhoto.kept(parameters.timeline(replacing: storedPhotos, now: now))
		replacePhotos(with: timeline)
		let primary = PersonPhoto.primary(of: timeline, birthday: CalendarDay(date: birthdate))
		appPicId = primary?.appPicId.uuidString
		originalPicId = primary?.originalPicId?.uuidString
		appPicCrop = primary?.appPicCrop?.storedValue
	}

	/// Gives a person saved before photo timelines, with a picture but no photo records, that picture as one undated photo
	/// added `now`; anyone else stays as they are.
	public func convertLegacyPicture(now: Date = Date()) {
		guard (photos ?? []).isEmpty, let picture = UUID(string: appPicId), let context = managedObjectContext,
			let record = context.addEntity(withType: CoreDataPersonPhoto.self)
		else { return }
		record.populate(
			with: PersonPhoto(
				id: picture, appPicId: picture, originalPicId: UUID(string: originalPicId), appPicCrop: PhotoCrop(storedValue: appPicCrop),
				addedAt: now))
		record.person = self
	}

	/// Runs `convertLegacyPicture(now:)` for everyone in `context` and saves.
	public static func convertLegacyPictures(in context: NSManagedObjectContext, now: Date = Date()) throws {
		let request = fetchRequest()
		request.predicate = NSPredicate(format: "appPicId != nil AND photos.@count == 0")
		for person in try context.fetch(request) {
			person.convertLegacyPicture(now: now)
		}
		if context.hasChanges { try context.save() }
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

}

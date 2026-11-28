import CoreData
import Foundation

/// One photo of a person's timeline as the store keeps it; see `PersonPhoto`.
@objc(CoreDataPersonPhoto)
public class CoreDataPersonPhoto: NSManagedObject {
	@NSManaged public var id: String?
	@NSManaged public var appPicId: String?
	@NSManaged public var originalPicId: String?
	/// `PhotoCrop.storedValue` of the portrait picture's region of the original.
	@NSManaged public var appPicCrop: String?
	/// `PhotoDatePrecision.rawValue`.
	@NSManaged public var precision: String?
	/// `CalendarDay.isoString`.
	@NSManaged public var takenDay: String?
	@NSManaged public var ageYears: NSNumber?
	/// `PhotoDateSource.rawValue`.
	@NSManaged public var source: String?
	/// `CalendarDay.isoString`.
	@NSManaged public var exifDay: String?
	@NSManaged public var addedAt: Date?
	@NSManaged public var person: CoreDataPerson?
}

extension CoreDataPersonPhoto {

	@nonobjc
	public class func fetchRequest() -> NSFetchRequest<CoreDataPersonPhoto> {
		NSFetchRequest<CoreDataPersonPhoto>(entityName: "CoreDataPersonPhoto")
	}

	/// The photo the record holds; nil without an identity or a picture. A value it can't read reads as unknown.
	public var photo: PersonPhoto? {
		guard let id = UUID(string: id), let appPicId = UUID(string: appPicId) else { return nil }
		return PersonPhoto(
			id: id, appPicId: appPicId, originalPicId: UUID(string: originalPicId), appPicCrop: PhotoCrop(storedValue: appPicCrop),
			precision: precision.flatMap(PhotoDatePrecision.init(rawValue:)) ?? .none,
			takenDay: takenDay.flatMap(CalendarDay.init(isoString:)), ageYears: ageYears?.intValue,
			source: source.flatMap(PhotoDateSource.init(rawValue:)) ?? .unspecified,
			exifDay: exifDay.flatMap(CalendarDay.init(isoString:)), addedAt: addedAt ?? person?.createdDate ?? .distantPast)
	}

	public func populate(with photo: PersonPhoto) {
		id = photo.id.uuidString
		appPicId = photo.appPicId.uuidString
		originalPicId = photo.originalPicId?.uuidString
		appPicCrop = photo.appPicCrop?.storedValue
		precision = photo.precision.rawValue
		takenDay = photo.takenDay?.isoString
		ageYears = photo.ageYears.map { NSNumber(value: $0) }
		source = photo.source.rawValue
		exifDay = photo.exifDay?.isoString
		addedAt = photo.addedAt
	}
}

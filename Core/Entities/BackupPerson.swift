import Foundation

/// A person as a backup keeps them: everything the store holds about them, with their pictures by identifier, which
/// `BackupDocument.photos` lists with the files that hold them.
public struct BackupPerson: Codable, Equatable, Sendable {
	public var id: UUID
	public var name: String
	/// The day and time of birth, as the store keeps it.
	public var birthday: Date
	public var createdDate: Date
	public var displayOrder: Int
	public var isOnWidget: Bool
	public var celebratesBirthdays: Bool
	public var appPicId: UUID?
	public var widgetPicId: UUID?
	public var originalPicId: UUID?
	public var appPicCrop: PhotoCrop?
	public var widgetPicCrop: PhotoCrop?
	/// Every photo of the timeline; nil in a version 1 backup, written before timelines, whose `appPicId` is the one photo.
	public var photos: [BackupPersonPhoto]?

	public init(_ person: Person) {
		id = person.id
		name = person.name
		birthday = person.birthday
		createdDate = person.createdDate
		displayOrder = person.displayOrder
		isOnWidget = person.isOnWidget
		celebratesBirthdays = person.celebratesBirthdays
		appPicId = person.appPicId
		widgetPicId = person.widgetPicId
		originalPicId = person.originalPicId
		appPicCrop = person.appPicCrop
		widgetPicCrop = person.widgetPicCrop
		photos = person.photos.map(BackupPersonPhoto.init)
	}

	/// The person with only the pictures in `stored`, the others gone, and so the photos whose portrait picture is gone.
	/// A framing that refers to a missing original goes with it, as for a picture picked before originals were kept.
	///
	/// The main picture is always that of the photo that stands for the person on `today`. When it is another photo than
	/// the backup's main picture, as when that one is among those gone, or a backup of an earlier version saved a month,
	/// a year or an age ahead of today over a photo taken since, it takes the backup's place as their main picture, and
	/// as their widget picture too, in place of the one framed from the other photo, so the app and the widget never show
	/// two different photos; a widget picture framed from the primary photo itself stays. A `.legacy` photo another
	/// photo took over from on `today` becomes an ordinary undated one, as a save makes it, and that photo takes the main
	/// and widget pictures the same way, as when a backup saved on one day is restored on an earlier one where another
	/// photo already stands for the person; see `PersonPhoto.settlingLegacy`.
	public func keepingPictures(_ stored: Set<UUID>, today: CalendarDay, calendar: Calendar = .current) -> BackupPerson {
		let kept = { (id: UUID?) in id.flatMap { stored.contains($0) ? $0 : nil } }
		var person = self
		person.appPicId = kept(appPicId)
		person.widgetPicId = kept(widgetPicId)
		person.originalPicId = kept(originalPicId)
		if person.appPicId == nil || (originalPicId != nil && person.originalPicId == nil) { person.appPicCrop = nil }
		if person.widgetPicId == nil || (originalPicId != nil && person.originalPicId == nil) { person.widgetPicCrop = nil }
		person.photos = photos?.compactMap { photo in
			guard stored.contains(photo.appPicId) else { return nil }
			var kept = photo
			kept.originalPicId = photo.originalPicId.flatMap { stored.contains($0) ? $0 : nil }
			if photo.originalPicId != nil && kept.originalPicId == nil { kept.appPicCrop = nil }
			return kept
		}
		guard let photos = person.photos else { return person }
		let birthDay = CalendarDay(date: birthday, calendar: calendar)
		let raw = photos.map(\.photo)
		let settled = PersonPhoto.settlingLegacy(raw, birthday: birthDay, today: today, calendar: calendar)
		person.photos = zip(photos, settled).map { photo, settled in
			var kept = photo
			kept.source = settled.source
			return kept
		}
		let primary = PersonPhoto.primary(of: settled, birthday: birthDay, today: today, calendar: calendar)
		if primary?.appPicId != appPicId || settled != raw {
			person.mirror(primary, replacing: appPicId)
		}
		return person
	}

	/// Makes `primary` the main picture, as the store keeps it. When it is another photo than the one of
	/// `previousAppPicId`, the widget picture, framed from that one, gives way to `primary`'s picture, which the widget
	/// fills its circle with until someone frames a new one. Without any photo left, a widget picture that survived stays,
	/// as the person's page shows it alone.
	mutating func mirror(_ primary: PersonPhoto?, replacing previousAppPicId: UUID?) {
		appPicId = primary?.appPicId
		originalPicId = primary?.originalPicId
		appPicCrop = primary?.appPicCrop
		guard let primary, primary.appPicId != previousAppPicId else { return }
		widgetPicId = primary.appPicId
		widgetPicCrop = nil
	}

	/// The person as a restore adds them: each photo of the timeline once, and the main and widget pictures those of the
	/// primary photo on `today` when the backup's main picture is not one of the timeline's. Throws for a timeline no
	/// version of the app could have saved, before any of its files is written.
	public func restorable(today: CalendarDay, calendar: Calendar = .current) throws -> BackupPerson {
		var person = self
		if let photos {
			var seen = Set<UUID>()
			let unique = photos.filter { seen.insert($0.id).inserted }
			guard unique.count <= Constants.photosPerPersonLimit, unique.allSatisfy(\.hasConsistentDate) else {
				throw BackupError.notABackup
			}
			person.photos = unique
		}
		return person.keepingPictures(Set(person.pictureIds), today: today, calendar: calendar)
	}

	/// Every picture the person refers to, each once, whichever roles and photos share it.
	public var pictureIds: [UUID] {
		var seen = Set<UUID>()
		let timeline = (photos ?? []).flatMap(\.pictureIds)
		return ([appPicId, widgetPicId, originalPicId].compactMap { $0 } + timeline).filter { seen.insert($0).inserted }
	}
}

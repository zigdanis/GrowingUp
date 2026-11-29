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
	public var photos: [PersonPhoto]?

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
		photos = person.photos
	}

	/// The person with only the pictures in `stored`, the others gone. A framing that refers to a missing original goes
	/// with it, as for a picture picked before originals were kept.
	public func keepingPictures(_ stored: Set<UUID>) -> BackupPerson {
		let kept = { (id: UUID) in stored.contains(id) ? id : nil }
		var person = self
		person.appPicId = appPicId.flatMap(kept)
		person.widgetPicId = widgetPicId.flatMap(kept)
		person.originalPicId = originalPicId.flatMap(kept)
		if person.appPicId == nil || (originalPicId != nil && person.originalPicId == nil) { person.appPicCrop = nil }
		if person.widgetPicId == nil || (originalPicId != nil && person.originalPicId == nil) { person.widgetPicCrop = nil }
		guard let photos, !photos.isEmpty else { return person }
		let timeline = PersonPhoto.kept(photos.compactMap { $0.renamingPictures(kept) })
		person.photos = timeline
		if !timeline.contains(where: { $0.appPicId == person.appPicId }) {
			person.mirror(PersonPhoto.primary(of: timeline, birthday: CalendarDay(date: birthday)), replacing: appPicId)
		}
		return person
	}

	mutating func mirror(_ primary: PersonPhoto?, replacing previousAppPicId: UUID?) {
		appPicId = primary?.appPicId
		originalPicId = primary?.originalPicId
		appPicCrop = primary?.appPicCrop
		guard let primary, primary.appPicId != previousAppPicId else { return }
		widgetPicId = primary.appPicId
		widgetPicCrop = nil
	}

	public var pictureIds: [UUID] {
		var seen = Set<UUID>()
		let timeline = (photos ?? []).flatMap(\.pictureIds)
		return ([appPicId, widgetPicId, originalPicId].compactMap { $0 } + timeline).filter { seen.insert($0).inserted }
	}
}

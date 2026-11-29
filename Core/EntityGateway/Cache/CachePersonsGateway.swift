//
//  CachePersonsGateway.swift
//  GrowingUp
//
//  Created by zigdanis on 02/04/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

/// Stores people's picture files beside the records `coreDataGateway` keeps, and removes the files nobody refers to any
/// more.
///
/// Adds, edits and removals run one at a time: each tells which files are no longer needed from the library as it stands
/// after its own change, so a change running alongside could otherwise make it remove a file that change had just stored
/// or still refers to. An edit made from a person another edit has changed since never overwrites that edit's changes;
/// see `reconciled(_:editing:over:)`.
public final class CachePersonsGateway: PersonsGateway, @unchecked Sendable {

	let coreDataGateway: PersonsGateway
	let imageStore: ImageStore
	private let mutations = SerialAsyncQueue()
	/// The calendar and clock that decide which photo stands for a person today, and whether a date lies ahead of it, as
	/// the store decides them on a save.
	private let calendar: Calendar
	private let now: @Sendable () -> Date

	public init(
		coreDataGateway: PersonsGateway, imageStore: ImageStore, calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date = { Date() }
	) {
		self.coreDataGateway = coreDataGateway
		self.imageStore = imageStore
		self.calendar = calendar
		self.now = now
	}

	public func add(parameters: AddPersonParameters) async throws -> Person {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let savedImages = try await saveNewImages(of: parameters, over: nil)
			do {
				try Task.checkCancellation()
				return try await coreDataGateway.add(parameters: parameters)
			} catch {
				await deleteBestEffort(savedImages)
				throw error
			}
		}
	}

	public func fetchPersons() async throws -> [Person] {
		try await coreDataGateway.fetchPersons()
	}

	public func fetchWidgetPersons() async throws -> [Person] {
		try await coreDataGateway.fetchWidgetPersons()
	}

	public func edit(person: Person, with parameters: AddPersonParameters) async throws -> Person {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let previous = try await storedState(of: person)
			let parameters = try reconciled(parameters, editing: person, over: previous)
			let savedImages = try await saveNewImages(of: parameters, over: previous)
			let updatedPerson: Person
			do {
				try Task.checkCancellation()
				updatedPerson = try await coreDataGateway.edit(person: person, with: parameters)
			} catch {
				await deleteBestEffort(savedImages)
				throw error
			}
			await deleteUnreferenced(storedImages(for: previous))
			return updatedPerson
		}
	}

	public func reorder(_ ids: [UUID]) async throws {
		try await coreDataGateway.reorder(ids)
	}

	public func remove(person: Person) async throws {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let previous = try await storedState(of: person)
			try await coreDataGateway.remove(person: person)
			await deleteUnreferenced(storedImages(for: previous))
		}
	}

	// MARK: - Concurrent edits

	/// `parameters`, made from `baseline`, the person as the caller last saw them, as they may be saved over `stored`, the
	/// person as the library holds them now.
	///
	/// An edit made from the person the library still holds saves as it is. One made from a person another edit has
	/// changed since, as from an editor a widget link opened on the people read before that edit landed, merges the name,
	/// the birthday, the birthday celebrations and the place on the widget one by one: what only that edit changed stays
	/// as it saved it, what only this one changed is saved, and a field both changed to different values throws
	/// `CoreError.personChanged`, before any file is written, so a new name never brings back the birthday that edit
	/// corrected.
	///
	/// The photos and pictures merge as one: an edit that leaves them alone keeps those the other edit saved, and one that
	/// changes them can neither remove the photos that edit stored nor bring back those it removed, so it throws.
	///
	/// A birthday that ends up beside photos it was not chosen with, the newer photos with this edit's birthday or this
	/// edit's photos with the other edit's birthday, may still hand the primary photo to another one, as when a photo
	/// dated by age moves before one dated to the day, or carry an age ahead of today. The widget picture was framed from
	/// the photo that stood for the person with the birthday it was saved with, so such an edit throws too, rather than
	/// leave the app and the widget showing two different photos.
	private func reconciled(_ parameters: AddPersonParameters, editing baseline: Person, over stored: Person) throws -> AddPersonParameters {
		let photosDiverged = photosDiffer(stored, from: baseline)
		let fieldsDiverged =
			!isSameInstant(stored.birthday, baseline.birthday) || trimmed(stored.name) != trimmed(baseline.name)
			|| stored.celebratesBirthdays != baseline.celebratesBirthdays || stored.isOnWidget != baseline.isOnWidget
		guard photosDiverged || fieldsDiverged else { return parameters }
		var merged = parameters
		// The editor saves its name trimmed, so a name stored with spaces around it, as before names were trimmed, is no
		// change of its own.
		merged.name = try merge(parameters.name, baseline: baseline.name, stored: stored.name) { trimmed($0) == trimmed($1) }
		merged.celebratesBirthdays = try merge(
			parameters.celebratesBirthdays, baseline: baseline.celebratesBirthdays, stored: stored.celebratesBirthdays, matches: ==)
		merged.isOnWidget = try merge(parameters.isOnWidget, baseline: baseline.isOnWidget, stored: stored.isOnWidget, matches: ==)
		let chosenBirthday = parameters.combinedDate(in: calendar)
		let birthday = try merge(chosenBirthday, baseline: baseline.birthday, stored: stored.birthday, matches: isSameInstant)
		if !isSameInstant(birthday, chosenBirthday) {
			merged.dayOfBirth = birthday
			merged.timeOfBirth = birthday
		}
		guard photosDiverged else {
			// This edit's photos, chosen with its own birthday, now saved with the one the other edit stored. They are checked
			// as this edit saw them, against the birthday it opened them with, as an age ahead of today it left alone may be.
			guard !isSameInstant(birthday, chosenBirthday) else { return merged }
			let photos = try parameters.savedTimeline(
				replacing: stored.photos, storedBirthday: baseline.birthday, now: now(), calendar: calendar)
			try ensureBirthdayKeepsPrimaryPhoto(of: photos.map(\.photo), from: chosenBirthday, to: birthday)
			return merged
		}
		guard try !parameters.changesPhotos(of: baseline, now: now(), calendar: calendar) else { throw CoreError.personChanged }
		// The other edit's photos, saved with its birthday, now with this edit's one, keep the primary photo it stored.
		try ensureBirthdayKeepsPrimaryPhoto(
			of: stored.photos, from: stored.birthday, to: birthday,
			primary: stored.primaryPhoto(today: .today(now: now(), calendar: calendar), calendar: calendar))
		return merged.keepingPhotos(of: stored)
	}

	/// The value of a field an edit made from `baseline` saves over `stored`: `stored`'s when only another edit changed
	/// it, `incoming` otherwise. Throws `CoreError.personChanged` when both edits changed it, to different values.
	private func merge<Value>(_ incoming: Value, baseline: Value, stored: Value, matches: (Value, Value) -> Bool) throws -> Value {
		guard !matches(stored, baseline) else { return incoming }
		guard matches(incoming, baseline) || matches(incoming, stored) else { throw CoreError.personChanged }
		return stored
	}

	/// `name` without the spaces and line breaks around it, as the editor saves it.
	private func trimmed(_ name: String) -> String {
		name.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	/// Whether two birthdays are the same in the whole seconds the store keeps of them.
	private func isSameInstant(_ lhs: Date, _ rhs: Date) -> Bool {
		floor(lhs.timeIntervalSinceReferenceDate) == floor(rhs.timeIntervalSinceReferenceDate)
	}

	/// Throws `CoreError.personChanged` when `photos`, whose primary photo and widget picture were settled for a person born
	/// at `previous`, would have another primary photo with a person born at `birthday`, or a month, a year or an age
	/// newly ahead of today, which no save accepts. `primary`, when given, is the photo stored as primary, which the widget
	/// picture was framed from, in place of the one `photos` rank first with `previous`.
	private func ensureBirthdayKeepsPrimaryPhoto(
		of photos: [PersonPhoto], from previous: Date, to birthday: Date, primary: PersonPhoto? = nil
	) throws {
		let today = CalendarDay.today(now: now(), calendar: calendar)
		let before = CalendarDay(date: previous, calendar: calendar)
		let after = CalendarDay(date: birthday, calendar: calendar)
		guard before != after else { return }
		let primaryBefore = primary ?? PersonPhoto.primary(of: photos, birthday: before, today: today, calendar: calendar)
		let primaryAfter = PersonPhoto.primary(of: photos, birthday: after, today: today, calendar: calendar)
		let aheadAfter = photos.contains { photo in
			photo.hasApproximateDateAhead(of: today, birthday: after, calendar: calendar)
				&& !photo.hasApproximateDateAhead(of: today, birthday: before, calendar: calendar)
		}
		guard primaryBefore?.id == primaryAfter?.id, !aheadAfter else { throw CoreError.personChanged }
	}

	/// Whether the photos and pictures of `stored` differ from those of `baseline`, in any role or region.
	private func photosDiffer(_ stored: Person, from baseline: Person) -> Bool {
		Set(stored.photos) != Set(baseline.photos) || stored.appPicId != baseline.appPicId || stored.widgetPicId != baseline.widgetPicId
			|| stored.originalPicId != baseline.originalPicId || stored.appPicCrop != baseline.appPicCrop
			|| stored.widgetPicCrop != baseline.widgetPicCrop
	}

	// MARK: - Images

	/// `person` as the library holds them now, which a change made meanwhile may have moved on from the caller's copy.
	private func storedState(of person: Person) async throws -> Person {
		try await coreDataGateway.fetchPersons().first { $0.id == person.id } ?? person
	}

	/// Everything stored for `person`, each file once, whichever roles and photos share it.
	private func storedImages(for person: Person) -> [PersonImage] {
		let timeline = person.photos.flatMap { [$0.appPicId, $0.originalPicId] }
		return unique(([person.appPicId, person.widgetPicId, person.originalPicId] + timeline).compactMap { $0 }).map {
			PersonImage(id: $0)
		}
	}

	/// Removes those of `candidates` that nobody in the library refers to any more, in any role or photo: a picture that
	/// became an original, one another person shares, or one of a photo the timeline keeps, stays.
	///
	/// The change is already saved, so the library is read even when the caller was cancelled meanwhile; a library that
	/// can't be read keeps every file, since a file left over costs only space and one removed too early loses a photo.
	private func deleteUnreferenced(_ candidates: [PersonImage]) async {
		let coreDataGateway = coreDataGateway
		let library: [Person]
		do {
			library = try await Task { try await coreDataGateway.fetchPersons() }.value
		} catch {
			Logging.logError(CoreError(error: error))
			return
		}
		let referenced = Set(library.flatMap { storedImages(for: $0).map(\.id) })
		await deleteBestEffort(candidates.filter { !referenced.contains($0.id) })
	}

	/// Stores the pictures and originals of the timeline `parameters` save over `current`, the person as the library
	/// holds them, or nil for a new one, that are new, held in memory or staged rather than already stored, each once: the
	/// pictures first, then the originals. A timeline the store refuses, such as one beyond
	/// `Constants.photosPerPersonLimit` or with a date ahead of today, throws before anything is written, and a failure
	/// removes what this call stored, never a file that was there before.
	private func saveNewImages(of parameters: AddPersonParameters, over current: Person?) async throws -> [PersonImage] {
		let photos = try parameters.savedTimeline(
			replacing: current?.photos ?? [], storedBirthday: current?.birthday, now: now(), calendar: calendar)
		let pictures = [parameters.appImage, parameters.widgetImage].compactMap { $0 } + photos.map(\.appImage)
		let originals = ([parameters.originalImage] + photos.map(\.originalImage)).compactMap { $0 }
		var savedImages = [PersonImage]()
		var seen = Set<UUID>()
		do {
			for picture in pictures where picture.uiImage != nil && seen.insert(picture.id).inserted {
				try Task.checkCancellation()
				guard await !imageStore.contains(picture) else { continue }
				try await imageStore.save(picture)
				savedImages.append(picture)
			}
			for original in originals where original.isHeldOutsideStore && seen.insert(original.id).inserted {
				try Task.checkCancellation()
				guard await !imageStore.contains(original) else { continue }
				try await imageStore.saveOriginal(original)
				savedImages.append(original)
			}
			return savedImages
		} catch {
			await deleteBestEffort(savedImages)
			throw error
		}
	}

	private func unique(_ ids: [UUID]) -> [UUID] {
		var seen = Set<UUID>()
		return ids.filter { seen.insert($0).inserted }
	}

	private func deleteBestEffort(_ images: [PersonImage]) async {
		for image in images {
			do {
				try await imageStore.delete(image)
			} catch {
				Logging.logError(CoreError(error: error))
			}
		}
	}
}

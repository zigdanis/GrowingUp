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
/// or still refers to. An edit made from photos another edit has changed since never overwrites them; see
/// `reconciled(_:editing:over:)`.
public final class CachePersonsGateway: PersonsGateway, @unchecked Sendable {

	let coreDataGateway: PersonsGateway
	let imageStore: ImageStore
	private let mutations = SerialAsyncQueue()
	/// The calendar and clock that decide which photo stands for a person today, as the store decides it on a save.
	private let calendar: Calendar
	private let now: @Sendable () -> Date

	public init(
		coreDataGateway: PersonsGateway, imageStore: ImageStore, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }
	) {
		self.coreDataGateway = coreDataGateway
		self.imageStore = imageStore
		self.calendar = calendar
		self.now = now
	}

	public func add(parameters: AddPersonParameters) async throws -> Person {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let savedImages = try await saveNewImages(of: parameters, over: [])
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
			let savedImages = try await saveNewImages(of: parameters, over: previous.photos)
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
	/// An edit made from the photos the library still holds saves as it is. One made from photos another edit has changed
	/// since, as from an editor a widget link opened on the people read before that edit landed, keeps the newer photos
	/// when it leaves the photos alone, as a new name does, and throws `CoreError.personChanged` when it changes them,
	/// before any file is written: it can neither remove the photos that edit stored nor bring back those it removed.
	///
	/// A new birthday leaves the photos alone but may still hand the primary photo to another one of the newer timeline,
	/// as when a photo dated by age moves before one dated to the day. The newer widget picture, which this edit keeps,
	/// was framed from the photo that stood for the person until then, so such an edit throws `CoreError.personChanged`
	/// too, rather than leave the app and the widget showing two different photos.
	private func reconciled(_ parameters: AddPersonParameters, editing baseline: Person, over stored: Person) throws -> AddPersonParameters {
		guard photosDiffer(stored, from: baseline) else { return parameters }
		guard try !parameters.changesPhotos(of: baseline) else { throw CoreError.personChanged }
		guard !movesPrimaryPhoto(of: stored, to: CalendarDay(date: parameters.combinedDate(), calendar: calendar)) else {
			throw CoreError.personChanged
		}
		return parameters.keepingPhotos(of: stored)
	}

	/// Whether `birthday` in place of `person`'s own hands the photo that stands for them today to another photo.
	private func movesPrimaryPhoto(of person: Person, to birthday: CalendarDay) -> Bool {
		let today = CalendarDay.today(now: now(), calendar: calendar)
		let current = person.primaryPhoto(today: today, calendar: calendar)
		let edited = PersonPhoto.primary(of: person.photos, birthday: birthday, today: today, calendar: calendar)
		return edited?.id != current?.id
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

	/// Stores the pictures and originals of the timeline `parameters` save over `current` that are new, held in memory or
	/// staged rather than already stored, each once: the pictures first, then the originals. A timeline beyond
	/// `Constants.photosPerPersonLimit` throws before anything is written, and a failure removes what this call stored,
	/// never a file that was there before.
	private func saveNewImages(of parameters: AddPersonParameters, over current: [PersonPhoto]) async throws -> [PersonImage] {
		let photos = try parameters.savedTimeline(replacing: current)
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

//
//  CachePersonsGateway.swift
//  GrowingUp
//
//  Created by zigdanis on 02/04/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

public final class CachePersonsGateway: PersonsGateway, @unchecked Sendable {

	let coreDataGateway: PersonsGateway
	let imageStore: ImageStore
	private let mutations = SerialAsyncQueue()

	public init(coreDataGateway: PersonsGateway, imageStore: ImageStore) {
		self.coreDataGateway = coreDataGateway
		self.imageStore = imageStore
	}

	public func add(parameters: AddPersonParameters) async throws -> Person {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let savedImages = try await saveNewImages(of: parameters)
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
			let savedImages = try await saveNewImages(of: parameters)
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

	/// In turn with edits: a pin saved while an editor saves the same person would otherwise fail one of the two saves.
	public func setOnWidget(_ isOnWidget: Bool, personID: UUID) async throws -> Person {
		try await mutations.run { [self] in
			try await coreDataGateway.setOnWidget(isOnWidget, personID: personID)
		}
	}

	public func remove(person: Person) async throws {
		try await mutations.run { [self] in
			try Task.checkCancellation()
			let previous = try await storedState(of: person)
			try await coreDataGateway.remove(person: person)
			await deleteUnreferenced(storedImages(for: previous))
		}
	}

	// MARK: - Images

	private func storedState(of person: Person) async throws -> Person {
		try await coreDataGateway.fetchPersons().first { $0.id == person.id } ?? person
	}

	private func storedImages(for person: Person) -> [PersonImage] {
		let ids = [person.appPicId, person.widgetPicId, person.originalPicId].compactMap { $0 } + person.photos.flatMap(\.pictureIds)
		return unique(ids).map { PersonImage(id: $0) }
	}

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

	private func saveNewImages(of parameters: AddPersonParameters) async throws -> [PersonImage] {
		let pictures = [parameters.widgetImage].compactMap { $0 } + parameters.photos.map(\.appImage)
		let originals = parameters.photos.compactMap(\.originalImage)
		var savedImages = [PersonImage]()
		var seen = Set<UUID>()
		do {
			for picture in pictures where picture.uiImage != nil && seen.insert(picture.id).inserted {
				try Task.checkCancellation()
				guard await !imageStore.contains(picture) else { continue }
				try await imageStore.save(picture)
				savedImages.append(picture)
			}
			for original in originals where (original.uiImage != nil || original.stagedOriginalURL != nil) && seen.insert(original.id).inserted {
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

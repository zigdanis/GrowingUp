//
//  PersonsGatewaySpy.swift
//  GrowingUpTests
//
//  Created by zigdanis on 16/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

@testable import Core
@testable import GrowingUp

class PersonsGatewaySpy: PersonsGateway {

	var addPersonParameters: AddPersonParameters!
	var addPersonResultToBeReturned: Result<Person, CoreError>!
	var addPersonCalled = false
	var fetchPersonsCalled = false
	var fetchPersonsCount = 0
	/// Runs inside `fetchPersons()` before its result, such as to hold a read open or to throw `CancellationError`.
	var onFetch: (@MainActor () async throws -> Void)?
	var onFetchWidgetPersons: (@MainActor () async -> Void)?
	var fetchPersonsResultToBeReturned: Result<[Person], CoreError>!
	var library: [Person] = []
	var editPersonCalled = false
	var editPersonResultToBeReturned: Result<Person, CoreError>!
	var removePersonCalled = false
	var removePersonResultToBeReturned: Result<Void, CoreError>!
	var reorderedIDs: [[UUID]] = []
	var reorderResultToBeReturned: Result<Void, CoreError> = .success(())
	var onReorder: (@MainActor () async -> Void)?
	var onAdd: (() -> Void)?
	var onEdit: (() -> Void)?
	var onRemove: (() -> Void)?
	/// Each `setOnWidget(_:personID:)` call, in order.
	var widgetMembershipChanges: [(personID: UUID, isOnWidget: Bool)] = []
	/// Thrown by `setOnWidget(_:personID:)` instead of saving.
	var setOnWidgetError: CoreError?

	func add(parameters: AddPersonParameters) async throws -> Person {
		addPersonCalled = true
		addPersonParameters = parameters
		onAdd?()
		let added = try addPersonResultToBeReturned.get()
		library.append(added)
		return added
	}

	func fetchPersons() async throws -> [Person] {
		fetchPersonsCalled = true
		fetchPersonsCount += 1
		try await onFetch?()
		guard let fetchPersonsResultToBeReturned else { return library }
		return try fetchPersonsResultToBeReturned.get()
	}

	func fetchWidgetPersons() async throws -> [Person] {
		await onFetchWidgetPersons?()
		return try fetchPersonsResultToBeReturned.get()
	}

	func edit(person: Person, with parameters: AddPersonParameters) async throws -> Person {
		editPersonCalled = true
		addPersonParameters = parameters
		onEdit?()
		let edited = try editPersonResultToBeReturned.get()
		if let index = library.firstIndex(where: { $0.id == person.id }) { library[index] = edited }
		return edited
	}

	/// Returns the person from the fetched people or the library with the new membership, and keeps it in the library.
	func setOnWidget(_ isOnWidget: Bool, personID: UUID) async throws -> Person {
		widgetMembershipChanges.append((personID, isOnWidget))
		if let setOnWidgetError { throw setOnWidgetError }
		let fetched = (try? fetchPersonsResultToBeReturned?.get()) ?? []
		guard var person = (library + fetched).first(where: { $0.id == personID }) else { throw CoreError.coreDataFetchFailed }
		person.isOnWidget = isOnWidget
		if let index = library.firstIndex(where: { $0.id == personID }) { library[index] = person }
		return person
	}

	func reorder(_ ids: [UUID]) async throws {
		reorderedIDs.append(ids)
		await onReorder?()
		try reorderResultToBeReturned.get()
	}

	func remove(person: Person) async throws {
		removePersonCalled = true
		onRemove?()
		try removePersonResultToBeReturned.get()
		library.removeAll { $0.id == person.id }
	}
}

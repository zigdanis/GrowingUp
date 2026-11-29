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
	/// Runs while `fetchWidgetPersons()` is in progress, as a save checks the widget's places.
	var onFetchWidgetPersons: (@MainActor () async -> Void)?
	var fetchPersonsResultToBeReturned: Result<[Person], CoreError>!
	/// The stored people `fetchPersons()` lists while no result is set; an add, edit or removal that lands changes it.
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

//
//  CoreDataStack.swift
//  GrowingUp
//
//  Created by zigdanis on 14/03/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import CoreData
import Foundation

public protocol CoreDataStack {
	var persistentContainer: NSPersistentContainer { get throws }
}

extension CoreDataStack {
	/// Runs `work` on a new background context and returns its value. `work` saves the changes it wants kept.
	///
	/// An error of `work` reaches the caller as a `CoreError`: its own as it is, any other wrapped. A container that fails
	/// to load throws its error unchanged. Cancellation only matters before the start; work that has begun runs to its end.
	/// A `lock` is held while `work` runs, so work under the same lock never interleaves.
	func perform<Value>(
		holding lock: NSLock? = nil, _ work: @escaping (NSManagedObjectContext) throws -> Value
	) async throws -> Value {
		try Task.checkCancellation()
		let container = try persistentContainer
		return try await withCheckedThrowingContinuation { continuation in
			container.performBackgroundTask { context in
				lock?.lock()
				defer { lock?.unlock() }
				do {
					continuation.resume(returning: try work(context))
				} catch {
					continuation.resume(throwing: error as? CoreError ?? CoreError(error: error))
				}
			}
		}
	}
}

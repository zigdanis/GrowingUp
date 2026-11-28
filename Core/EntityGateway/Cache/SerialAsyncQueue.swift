import Foundation

/// Runs async operations one at a time, each once the one submitted before it has finished, in the order they were
/// submitted. Cancelling a caller cancels its own operation, never the others.
final class SerialAsyncQueue: @unchecked Sendable {
	private let lock = NSLock()
	/// Finishes once the last operation submitted has, whether it returned or threw.
	private var tail: Task<Void, Never>?

	func run<Value: Sendable>(_ operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
		try Task.checkCancellation()
		let task = lock.withLock {
			let previous = tail
			let task = Task { () async throws -> Value in
				await previous?.value
				try Task.checkCancellation()
				return try await operation()
			}
			tail = Task { _ = try? await task.value }
			return task
		}
		return try await withTaskCancellationHandler {
			try await task.value
		} onCancel: {
			task.cancel()
		}
	}
}

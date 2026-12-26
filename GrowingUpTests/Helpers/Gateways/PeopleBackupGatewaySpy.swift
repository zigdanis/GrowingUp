import Foundation

@testable import Core

/// A backup gateway that returns what a test sets, or what `base` holds, and records the backups it was asked to restore.
final class PeopleBackupGatewaySpy: PeopleBackupGateway, @unchecked Sendable {
	var snapshotResult: Result<LibrarySnapshot, Error> = .success(
		LibrarySnapshot(document: BackupDocument(createdAt: Date(), appVersion: "1", deviceModel: "iPhone", people: [], photos: []), photoSources: [:]))
	var restoreResult: Result<RestoreSummary, Error> = .success(
		RestoreSummary(peopleAdded: 1, peopleAlreadyPresent: 0, intoEmptyLibrary: true))
	/// A real library whose snapshots this one returns instead of `snapshotResult`.
	var base: PeopleBackupGateway?
	/// Runs inside `snapshot` once the library is read, such as to hold the snapshot while a test acts.
	var onSnapshot: (@MainActor () async -> Void)?
	private(set) var snapshotCount = 0
	private(set) var restored: [BackupDocument] = []

	func snapshot(createdAt: Date, appVersion: String, deviceModel: String) async throws -> LibrarySnapshot {
		snapshotCount += 1
		let snapshot =
			if let base {
				try await base.snapshot(createdAt: createdAt, appVersion: appVersion, deviceModel: deviceModel)
			} else {
				try snapshotResult.get()
			}
		await onSnapshot?()
		return snapshot
	}

	func restore(_ backup: LoadedBackup) async throws -> RestoreSummary {
		restored.append(backup.document)
		return try restoreResult.get()
	}
}

import Core
import Foundation
import Observation
import UIKit

/// Settings' Backup: "Export all data" writes every person and photo to one file for the share sheet, "Import from file"
/// reads such a file and, once the person confirms, adds whoever the app lacks, and with an iCloud backup, its list of
/// backups and the empty mosaic's offer restore from iCloud the same way. A restore never changes or deletes anyone.
@MainActor
@Observable
final class BackupPresenter {
	var alert: BackupAlert?
	/// The library's backup in iCloud; nil where there is none, as in tests, previews and UI-test launches.
	@ObservationIgnored let iCloud: ICloudBackupService?
	@ObservationIgnored private let gateway: PeopleBackupGateway?
	@ObservationIgnored private let archive: BackupArchive
	@ObservationIgnored private let analytics: AnalyticsGateway
	/// Whether the people are loaded; until then nothing can be exported or restored next to them.
	@ObservationIgnored private let isLibraryLoaded: () -> Bool
	/// Shows the people a restore added.
	@ObservationIgnored private let libraryRestored: () async -> Void
	@ObservationIgnored private let now: () -> Date
	/// "Export all data", from the tap to the file's removal.
	@ObservationIgnored private let exportSession: FileExportSession
	/// "Import from file" and the restores from iCloud, from the pick to the removal of the unpacked files.
	@ObservationIgnored private let importSession: BackupImportSession
	/// The restore under way, which tests wait for.
	@ObservationIgnored private(set) var restoreTask: Task<Void, Never>?

	init(
		gateway: PeopleBackupGateway?, iCloud: ICloudBackupService? = nil, archive: BackupArchive = .temporary,
		analytics: AnalyticsGateway, isLibraryLoaded: @escaping () -> Bool, libraryRestored: @escaping () async -> Void,
		now: @escaping () -> Date = Date.init
	) {
		self.gateway = gateway
		self.iCloud = iCloud
		self.archive = archive
		exportSession = FileExportSession(removeFiles: archive.removeExports)
		importSession = BackupImportSession(removeFiles: archive.removeImports)
		self.analytics = analytics
		self.isLibraryLoaded = isLibraryLoaded
		self.libraryRestored = libraryRestored
		self.now = now
	}

	var export: FileExport { exportSession.state }
	var isAvailable: Bool { gateway != nil && isLibraryLoaded() }
	var isBusy: Bool { export == .preparing || importSession.isBusy }
	/// Whether a picked file is being read.
	var isReading: Bool { importSession.isReading }
	var isRestoring: Bool { importSession.isRestoring }
	/// The iCloud backup being loaded to restore, by `BackupCandidate.id`.
	var loadingCandidateID: String? { importSession.loadingCandidateID }
	/// A backup read and checked, waiting for the person's confirmation.
	var pendingRestore: PendingRestore? {
		get { importSession.pending }
		set { importSession.pending = newValue }
	}

	// MARK: - Export

	/// Writes the whole library as one file for the share sheet.
	func startExport() async {
		guard let gateway, isLibraryLoaded(), !isBusy else { return }
		let createdAt = now()
		let archive = archive
		var peopleCount = 0
		let result = await exportSession.run {
			let snapshot = try await gateway.snapshot(createdAt: createdAt, appVersion: Self.appVersion, deviceModel: Self.deviceModel)
			peopleCount = snapshot.document.people.count
			return try await Task.detached(priority: .userInitiated) { try archive.export(snapshot) }.value
		}
		switch result {
		case .success:
			analytics.track(.dataExported(peopleCount: peopleCount))
		case .failure(let error):
			let isTooLarge = (error as? BackupError) == .tooLarge
			alert = isTooLarge ? .exportTooLarge : .exportFailed
			if !isTooLarge { analytics.report(AnalyticsFailure(operation: "export_data", error: error)) }
		case nil:
			break
		}
	}

	/// Forgets the file once the share sheet closed, and removes it from the device's temporary files.
	func finishExport() {
		exportSession.finish()
	}

	// MARK: - Import

	/// Reads the backup file the person picked and asks to confirm the restore.
	func open(pickedFile url: URL) async {
		guard gateway != nil, isLibraryLoaded(), !isBusy else { return }
		let archive = archive
		let result = await importSession.read {
			try await Task.detached(priority: .userInitiated) { try archive.openPicked(url) }.value
		}
		guard case .failure(let error) = result else { return }
		alert = .unreadable(error as? BackupError)
		// A file that is no backup is the person's pick, not the app's failure.
		if error as? BackupError == nil {
			analytics.report(AnalyticsFailure(operation: "import_data", error: error))
		}
	}

	// MARK: - iCloud

	/// The backup the empty mosaic offers to restore, while the iCloud backup is on and the people are loaded.
	var restoreOffer: BackupCandidate? {
		guard gateway != nil, isLibraryLoaded() else { return nil }
		return iCloud?.restoreOffer
	}

	/// An empty library may be a reinstall: looks in iCloud for a backup to offer, as at launch and on return to the app.
	func lookForBackupToRestore(libraryIsEmpty: Bool) async {
		guard libraryIsEmpty, gateway != nil, isLibraryLoaded(), let iCloud, iCloud.isEnabled, !iCloud.isRestoreOfferDismissed
		else { return }
		await iCloud.refreshCandidates()
	}

	/// Loads a backup picked in the list of iCloud backups and asks to confirm the restore.
	func open(_ candidate: BackupCandidate) async {
		_ = await load(candidate, asksFirst: true)
	}

	/// Restores the backup the empty mosaic offers, whose card is the confirmation.
	func restoreOffered(_ candidate: BackupCandidate) async {
		guard let backup = await load(candidate, asksFirst: false) else { return }
		await confirmRestore(PendingRestore(backup: backup, source: .icloud))?.value
	}

	/// The backup `candidate` stands for with every photo checked; nil, with the alert saying why, when it can't be
	/// loaded whole. A photo iCloud could not download fails the load: restoring without it would lose it for good.
	private func load(_ candidate: BackupCandidate, asksFirst: Bool) async -> LoadedBackup? {
		guard gateway != nil, let iCloud, isLibraryLoaded(), !isBusy else { return nil }
		let result = await importSession.load(candidate.id, asksFirst: asksFirst) {
			try await iCloud.loadBackup(candidate, stagingDirectory: archive.stagingFolder())
		}
		switch result {
		case .success(let backup):
			return backup
		case .failure(let error):
			alert = .iCloudUnreadable(error as? BackupError)
			return nil
		case nil:
			return nil
		}
	}

	/// Removes a backup from iCloud, as the list's swipe and its confirmation ask; the people in the app stay as they are.
	func delete(_ candidate: BackupCandidate) async {
		guard let iCloud else { return }
		do {
			try await iCloud.deleteBackup(candidate)
		} catch {
			alert = .deleteFailed
			analytics.report(AnalyticsFailure(operation: "delete_backup", error: error))
		}
	}

	// MARK: - Restore

	/// Starts adding the people of the confirmed backup that the library lacks. The restore owns the backup's files from
	/// this moment, so the confirmation closing afterwards can't take them away.
	@discardableResult
	func confirmRestore(_ pending: PendingRestore) -> Task<Void, Never>? {
		guard let gateway, !isRestoring else { return nil }
		// Restoring next to people that could not be read would match them against nothing.
		guard isLibraryLoaded() else {
			importSession.refuse()
			alert = .restoreFailed
			return nil
		}
		let task = importSession.restore { await self.restore(pending, with: gateway) }
		restoreTask = task
		return task
	}

	private func restore(_ pending: PendingRestore, with gateway: PeopleBackupGateway) async {
		do {
			let summary = try await gateway.restore(pending.backup)
			await libraryRestored()
			alert = .restored(summary)
			analytics.track(
				.dataRestored(
					source: pending.source, peopleAdded: summary.peopleAdded, peopleAlreadyPresent: summary.peopleAlreadyPresent,
					intoEmptyLibrary: summary.intoEmptyLibrary))
		} catch {
			alert = .restoreFailed
			analytics.report(AnalyticsFailure(operation: "restore_backup", error: error))
		}
	}

	/// The confirmation closed: its own buttons say whether to restore, so this only forgets the question.
	func dismissRestoreConfirmation() {
		pendingRestore = nil
	}

	/// The person chose not to restore the backup they picked; its unpacked files go.
	func cancelRestore() {
		importSession.cancel()
	}

	/// Drops what the sheet left when it closes: a finished export goes now, one still being written as soon as it is
	/// done; a file still being read is never offered, and a backup waiting for confirmation is not restored. A restore
	/// under way finishes.
	func abandon() {
		exportSession.abandon()
		importSession.abandon()
	}

	/// The version and build that writes a backup, such as `3.2 (50)`.
	static var appVersion: String { AppVersion.current.display }

	/// The kind of device, such as `iPhone` or `iPad`; never its name.
	static var deviceModel: String { UIDevice.current.model }
}

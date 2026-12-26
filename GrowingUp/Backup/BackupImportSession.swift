import Core
import Foundation
import Observation

/// A backup on its way into the library, from a picked file or iCloud: read, confirmed by the person, then restored. It
/// owns the unpacked files behind it, which stay while a backup waits for an answer or is being restored and go when it
/// fails, is turned down or is done. Starting one step while another runs is the caller's to prevent, with `isBusy`.
@MainActor
@Observable
final class BackupImportSession {
	/// Whether a picked file is being read.
	private(set) var isReading = false
	/// The iCloud backup being loaded to restore, by `BackupCandidate.id`.
	private(set) var loadingCandidateID: String?
	private(set) var isRestoring = false
	/// A backup read and checked, waiting for the person's confirmation. Clearing it only forgets the question and keeps
	/// the files: SwiftUI may close the confirmation before it runs the chosen button.
	var pending: PendingRestore?
	/// Empties the folder the imports are unpacked to.
	@ObservationIgnored private let removeFiles: () -> Void
	/// Counts closed sheets, so a backup read for one never asks to be restored later.
	@ObservationIgnored private var closedSheets = 0

	init(removeFiles: @escaping () -> Void) {
		self.removeFiles = removeFiles
	}

	var isBusy: Bool { isReading || isRestoring || loadingCandidateID != nil }

	/// Reads a picked file, asks to confirm its restore and says how it went; nil when the sheet closed meanwhile, so
	/// nobody is left to tell.
	func read(_ read: @MainActor () async throws -> LoadedBackup) async -> Result<LoadedBackup, Error>? {
		isReading = true
		pending = nil
		let closedBefore = closedSheets
		let result = await outcome(of: read)
		isReading = false
		guard closedBefore == closedSheets else {
			removeFiles()
			return nil
		}
		switch result {
		case .success(let backup): pending = PendingRestore(backup: backup, source: .file)
		case .failure: removeFiles()
		}
		return result
	}

	/// Loads the iCloud backup `candidateID` and says how it went. With `asksFirst` it then asks to confirm the restore,
	/// unless the sheet closed meanwhile, which gives nil; a failure is told even then. Without it, the caller restores
	/// the backup at once.
	func load(
		_ candidateID: String, asksFirst: Bool, _ load: @MainActor () async throws -> LoadedBackup
	) async -> Result<LoadedBackup, Error>? {
		loadingCandidateID = candidateID
		pending = nil
		let closedBefore = closedSheets
		let result = await outcome(of: load)
		loadingCandidateID = nil
		switch result {
		case .success(let backup) where asksFirst:
			guard closedBefore == closedSheets else {
				removeFiles()
				return nil
			}
			pending = PendingRestore(backup: backup, source: .icloud)
		case .success: break
		case .failure: removeFiles()
		}
		return result
	}

	/// Restores the confirmed backup, whose files go once `restore` is done; nil while another restore runs. The restore
	/// owns the files from this moment, so the confirmation or the sheet closing afterwards can't take them away.
	func restore(_ restore: @escaping @MainActor () async -> Void) -> Task<Void, Never>? {
		guard !isRestoring else { return nil }
		pending = nil
		isRestoring = true
		return Task {
			await restore()
			isRestoring = false
			removeFiles()
		}
	}

	/// The confirmed backup can't be restored after all: its files go at once.
	func refuse() {
		pending = nil
		removeFiles()
	}

	/// The person chose not to restore the backup; its files go, unless a read or a restore under way needs them.
	func cancel() {
		pending = nil
		if !isReading, !isRestoring { removeFiles() }
	}

	/// Drops what the sheet left when it closes: a backup still being read or loaded is never offered, and one waiting for
	/// confirmation is not restored. A restore under way finishes.
	func abandon() {
		closedSheets += 1
		cancel()
	}

	private func outcome(of work: @MainActor () async throws -> LoadedBackup) async -> Result<LoadedBackup, Error> {
		do {
			return .success(try await work())
		} catch {
			return .failure(error)
		}
	}
}

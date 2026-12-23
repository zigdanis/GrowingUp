import Foundation
import Observation

/// The export a sheet offers, from the tap to the moment its file goes. Files leave with the sheet: one the sheet closed
/// on while it was being written is removed as soon as it is done, and never opens the share sheet. Until then the
/// session stays preparing, so a new export cannot start into the folder that cleanup empties.
@MainActor
@Observable
final class FileExportSession {
	private(set) var state: FileExport = .idle
	/// Empties the folder the exports are written to.
	@ObservationIgnored private let removeFiles: () -> Void
	/// Counts exports and closed sheets, so an export can tell that its sheet closed meanwhile.
	@ObservationIgnored private var generation = 0

	init(removeFiles: @escaping () -> Void) {
		self.removeFiles = removeFiles
	}

	/// Writes a file for the share sheet and says how it went, once `state` shows it; nil when nobody is left to tell,
	/// as the sheet closed meanwhile, or when another export is still being written.
	func run(_ write: @MainActor () async throws -> URL) async -> Result<URL, Error>? {
		guard state != .preparing else { return nil }
		state = .preparing
		generation += 1
		let started = generation
		let result: Result<URL, Error>
		do {
			result = .success(try await write())
		} catch {
			result = .failure(error)
		}
		guard started == generation else {
			removeFiles()
			state = .idle
			return nil
		}
		switch result {
		case .success(let url): state = .ready(url)
		case .failure: state = .idle
		}
		return result
	}

	/// Forgets the file once the share sheet closed, and removes it from the device's temporary files.
	func finish() {
		guard state != .preparing else { return }
		state = .idle
		removeFiles()
	}

	/// Drops the export when the sheet that offers it closes: a finished file goes now, one still being written as soon as
	/// it is done.
	func abandon() {
		generation += 1
		finish()
	}
}

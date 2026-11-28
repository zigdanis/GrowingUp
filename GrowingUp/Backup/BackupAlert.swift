import Core
import Foundation

/// What the Backup alert tells after an export, an import, a restore or a deletion from iCloud.
enum BackupAlert: Identifiable, Equatable {
	case restored(RestoreSummary)
	/// The store refused the people, or the library could not be read first; nothing was added.
	case restoreFailed
	/// The backup could not be read; `reason` is nil for an error no `BackupError` names.
	case unreadable(BackupError?)
	/// A backup in iCloud could not be loaded whole, as with a photo iCloud could not download; trying again may work.
	case iCloudUnreadable(BackupError?)
	case exportFailed
	/// The library would make a file larger than a backup may be, which no import could open; see `BackupError.tooLarge`.
	case exportTooLarge
	case deleteFailed

	var id: String {
		switch self {
		case .restored: "restored"
		case .restoreFailed: "restoreFailed"
		case .unreadable: "unreadable"
		case .iCloudUnreadable: "iCloudUnreadable"
		case .exportFailed: "exportFailed"
		case .exportTooLarge: "exportTooLarge"
		case .deleteFailed: "deleteFailed"
		}
	}

	var title: String {
		switch self {
		case .restored: String(localized: "Backup restored")
		case .restoreFailed: String(localized: "Couldn't restore the backup")
		case .unreadable, .iCloudUnreadable: String(localized: "Couldn't open the backup")
		case .exportFailed, .exportTooLarge: String(localized: "Couldn't export the data")
		case .deleteFailed: String(localized: "Couldn't delete the backup")
		}
	}

	var message: String {
		switch self {
		case .restored(let summary):
			let everyoneHere = !summary.addedAnything && summary.peopleOverLimit == 0
			var lines = [
				everyoneHere
					? String(localized: "Everyone in this backup is already in the app.")
					: String(localized: "People added: \(summary.peopleAdded).")
			]
			if summary.peopleOverLimit > 0 {
				lines.append(String(localized: "Not added because the app keeps up to 20 people: \(summary.peopleOverLimit)."))
			}
			return lines.joined(separator: "\n")
		case .restoreFailed:
			return String(localized: "Nothing was changed. Try again.")
		case .unreadable(.newerVersion), .iCloudUnreadable(.newerVersion):
			return String(localized: "This backup was made by a newer version of GrowingUp. Update the app and try again.")
		case .unreadable(.some):
			// A backup too large to unpack reads as not a backup: see `BackupArchive.open(_:)`.
			return String(localized: "This file is not a GrowingUp backup, or it is damaged.")
		case .unreadable(nil), .iCloudUnreadable:
			return String(localized: "Couldn't read the backup. Check your internet connection and try again.")
		case .exportFailed:
			return String(localized: "Your people and photos are still saved on this device. Try again in a moment.")
		case .exportTooLarge:
			return String(localized: "Your library is too large for one backup file. Remove some photos and try again.")
		case .deleteFailed:
			return String(localized: "Try again in a moment.")
		}
	}
}

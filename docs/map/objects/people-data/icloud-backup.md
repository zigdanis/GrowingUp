---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/Gateways/PeopleBackupGateway.swift
description: A copy of the library in iCloud Documents - BackupDocument, BackupPerson, one folder per install
verified: 2026-12-05
commit: 5acae5fe
---

# iCloud backup

A file copy of the whole library in the app's iCloud container, so deleting the app or changing phones keeps it: `backup.json` (`BackupDocument`) plus photo files, written by `ICloudBackupService` through `PeopleBackupGateway`.

## Why this shape

A file copy, not a synced store: restore **adds** the people the library lacks and never changes anyone already there, so two devices never merge. Each install writes only its own folder (named by an install UUID), so a reinstall never overwrites the backup it should restore. The previous complete copy is kept as `backup-previous.json`, so a bad write never leaves no good copy. Photo files are named by SHA-256 so unchanged photos are not re-uploaded.

## Shape

- Gateway: `snapshot` (whole library, mosaic order) and `restore` (adds missing people in one save) - `Core/Gateways/PeopleBackupGateway.swift:4-10`
- Document: format `growingup-backup`, version 2, `people`, `photos`, `appVersion`, `deviceModel` (never the device name) - `Core/Entities/BackupDocument.swift:5-29`; at most 64 MB, `Core/EntityGateway/LocalPersistance/BackupCodec.swift:8`
- Person as kept: `Core/Entities/BackupPerson.swift:5-35`; dropping missing pictures and re-picking the primary: lines 39-63
- Folder layout and write order (photos first, document last): `Core/EntityGateway/LocalPersistance/BackupFolder.swift:3-45`; per-install root: `Core/EntityGateway/LocalPersistance/BackupFolderStore.swift:3-23`
- Restore: matched by id or by name+birthday, re-pins only up to `widgetPeopleLimit` - `Core/EntityGateway/LocalPersistance/CoreDataPeopleBackupGateway.swift:80-111`
- Container `iCloud.pro.ziganshin.GrowingUp`, outside `Documents` so Files never lists it; Debug `GROWINGUP_BACKUP=local` writes to `Application Support/DebugBackups` - `GrowingUp/Backup/ICloudBackupService+Live.swift:7-38`
- When it writes (a few seconds after a change, at once on background): `GrowingUp/Backup/ICloudBackupService.swift:6-12`

## Connected to

- **owns:** backup folders in the ubiquity container
- **owned-by:** the app target (`GrowingUp/Backup/`); the widget never backs up
- **joins:** [person](person.md), [person-photo](person-photo.md), [photo-files](photo-files.md), [pinned-people](../widget/pinned-people.md)
- **looks-like-but-is-not:** [preserved-store](preserved-store.md) (`SQLiteStoreBackup`, local recovery); CloudKit sync (deliberately absent)

## If you change this

- **Hits:** `BackupPerson` (new person fields must be added here or they are lost on restore); `BackupDocument.currentFormatVersion` when old readers cannot read it; `BackupCodec` validation; restore's re-pin limit.
- **Does not hit:** the [people-store](people-store.md) model or the widget.

## Surfaces

| Surface | Role |
|---|---|
| app Settings and empty-mosaic restore offer | read / write |
| iCloud (Apple) | stores and uploads in its own time |
| analytics | failures reported through `AnalyticsGateway` (`GrowingUp/Backup/ICloudBackupService.swift:187`) |

## See

- Source: [PeopleBackupGateway.swift](../../../../Core/Gateways/PeopleBackupGateway.swift)

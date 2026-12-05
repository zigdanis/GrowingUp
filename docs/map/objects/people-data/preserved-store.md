---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/Entities/PreservedStore.swift
description: An earlier library the app could not open, set aside unchanged with its photos
verified: 2026-12-05
commit: 5acae5fe
---

# Preserved store (recovery)

An earlier library this version could not open, moved aside unchanged instead of deleted: `PreservedStore`, managed by `PreservedStoreLibrary`. In code the move is `SQLiteStoreBackup`, which is **not** the [iCloud backup](icloud-backup.md).

## Why this shape

When the model is explicitly incompatible, the app must still start with an empty library, but the person's data must not be destroyed. So the SQLite files move into a timestamped sibling folder with a manifest, the loose photo files are linked in while the new store is still empty, and the person can export or delete it later. Only three Core Data error codes allow this; any other failure leaves the store in place.

## Shape

- Value: `id` (folder name), `preservedAt`, `cause`, `appVersion`, `hasPreservedPhotos`, `isReported`, `byteCount` - `Core/Entities/PreservedStore.swift:5-18`
- Move, journaled so an interrupted move resumes on next load: `Core/EntityGateway/LocalPersistance/SQLiteStoreBackup.swift:8-25`, resume at line 56
- Trigger and retry once: `Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift:52-60`; allowed errors: `Core/EntityGateway/LocalPersistance/PersistentStoreRecovery.swift:7-11`
- Operations (list, keep photos, mark reported, export, delete): `Core/Gateways/PreservedStoreGateway.swift:4-17`, `Core/EntityGateway/LocalPersistance/PreservedStoreLibrary.swift:15-19`

## Connected to

- **owns:** its folder: SQLite files, `Photos/`, manifest
- **owned-by:** [app-group-container](app-group-container.md), next to [people-store](people-store.md)
- **joins:** [photo-files](photo-files.md) (hard-linked or copied in)
- **looks-like-but-is-not:** [icloud-backup](icloud-backup.md); the first-release upgrade, which converts a store in place instead of setting it aside

## If you change this

- **Hits:** `PersistentStoreRecovery.shouldBackUp` (widening it risks setting aside a readable library); `PreservedStoreManifest`; the app's recovery screens and the one-time crash report.
- **Does not hit:** iCloud backups; normal lightweight migrations.

## Surfaces

| Surface | Role |
|---|---|
| store load (app or widget) | writes (moves the store) |
| app recovery UI | read / export / delete |
| crash reporting | one report per store, no content |

## See

- Source: [PreservedStore.swift](../../../../Core/Entities/PreservedStore.swift)

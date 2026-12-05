---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift
description: The Core Data library GrowingUp.sqlite, its model versions, migrations and load-time repair
verified: 2026-12-05
commit: 5acae5fe
---

# People store

The library: one Core Data SQLite store, `GrowingUp.sqlite`, opened by `CoreDataStackImplementation` from the [App Group](app-group-container.md) so the app and the widget share it.

## Why this shape

A plain `NSPersistentContainer`, never CloudKit: the iCloud entitlement exists only for [file backups](icloud-backup.md), and mirroring would merge the live store across devices (`CoreDataStackImplementation.swift:107-109`). Every model change is a new version with lightweight migration, recorded in `migrations/NN-*.md`. Loading repairs before it serves: it finishes an interrupted recovery, upgrades a 2019 first-release store, sets aside an incompatible store as a [preserved store](preserved-store.md), and converts legacy pictures, all under a file-coordination claim so app and widget never do it twice. Only success is cached, so a widget locked out before first unlock retries later.

## Shape

- Location: `<App Group>/Application Support/GrowingUp.sqlite` - `Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift:103-105`
- Load sequence: `Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift:29-73`; options (sync add, automatic, inferred mapping) at lines 121-126
- Model versions in `GrowingUp.xcdatamodeld`: `GrowingUp`, `GrowingUpSixPeople`, `GrowingUpCelebrations`, `GrowingUpDisplayOrder`, `GrowingUpOriginalPhotos`, `GrowingUpPhotoTimeline` (current, `.xccurrentversion`)
- Entities in the current model: `CoreDataPerson`, `CoreDataPersonPhoto`, `AccessToWidget` (`widgetPersons` `maxCount="6"`) - `GrowingUpPhotoTimeline.xcdatamodel/contents:3-5`
- First releases: separate `GrowingUpFirstRelease.xcdatamodel` plus `FirstReleaseStoreUpgrade` and `FirstReleasePersonMigrationPolicy`, run only after an `NSMigrationError` - `CoreDataStackImplementation.swift:47-51`, `FirstReleaseStoreUpgrade.swift:4-16`
- Which errors may move a store aside: `Core/EntityGateway/LocalPersistance/PersistentStoreRecovery.swift:7-11`
- Every entity and property name of every version, used to keep values out of error reports: `Core/EntityGateway/LocalPersistance/StoreSchemaNames.swift:6-13`

## Connected to

- **owns:** [person](person.md), [person-photo](person-photo.md), [pinned-people](../widget/pinned-people.md) rows
- **owned-by:** [app-group-container](app-group-container.md)
- **joins:** [preserved-store](preserved-store.md) on failed load
- **looks-like-but-is-not:** the iCloud backup (a file copy, not a store); `migrations/07-concurrency-direction.md` (a discussion, no model change)

## If you change this

- **Hits:** a new `.xcdatamodel` version and `.xccurrentversion`; a `migrations/NN-*.md` record; `StoreSchemaNames` picks up new names automatically; the Telegram-style progress screen rule in the root `AGENTS.md` if the migration is slow; `.macroscope/correctness/correctness.md:36`.
- **Does not hit:** photo files (they live beside the store, not in it); the backup format, unless a stored field must survive a restore.

## Surfaces

| Surface | Role |
|---|---|
| app (`SceneConfigurator.swift:88`) | read / write |
| widget (`WidgetPersonLoader.swift:19`) | read; may run the load-time repair |
| UI tests and App Store captures | a separate `UITestStore` at its own URL, seeded with demo people (`GrowingUp/Testing/UITestStore.swift:5-25`) |

## See

- Source: [CoreDataStackImplementation.swift](../../../../Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift)
- As built: [migrations/](../../../../migrations/)

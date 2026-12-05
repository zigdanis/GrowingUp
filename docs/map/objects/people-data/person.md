---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/Entities/Person.swift
description: A person in the library - Person struct, stored as a CoreDataPerson row
verified: 2026-12-05
commit: 5acae5fe
---

# Person

A person someone follows the age of: `Person` in code, stored as a `CoreDataPerson` row, drawn by widgets as a [`WidgetPerson`](../widget/widget-person.md) and kept by backups as a `BackupPerson`.

## Why this shape

`Person` is a plain `Sendable` value so no `NSManagedObject` crosses a concurrency boundary; `CoreDataPerson.person` converts at the edge. Its `Comparable` order (`displayOrder`, then `createdDate`) is the single mosaic order the app pages, the widgets and their deep links share. The person-level `appPicId` / `originalPicId` / `appPicCrop` are **leftover**: since the photo timeline they are mirrored from the primary [photo](person-photo.md) on every save, so the widget and old backups keep reading them.

## Shape

- Fields: `id`, `name`, `birthday` (date and time of birth), `appPicId`, `widgetPicId`, `originalPicId`, `appPicCrop`, `widgetPicCrop`, `isOnWidget`, `createdDate`, `celebratesBirthdays`, `displayOrder`, `photos` - `Core/Entities/Person.swift:11-31`
- Order: `Core/Entities/Person.swift:112-116`; the store sorts the same way in `Core/EntityGateway/LocalPersistance/CoreDataPersonsGateway.swift:15-18`
- `hasPhoto` counts a widget picture alone as a photo - `Core/Entities/Person.swift:64-66`
- Stored row: all ids are `String?`, `birthdate` (not `birthday`), `isOnWidget` is derived from `accessToWidget != nil` - `Core/EntityGateway/LocalPersistance/CoreDataPerson.swift:13-35`
- Row to value: `Core/EntityGateway/LocalPersistance/CoreDataPerson.swift:48-63`; an unparsable `id` becomes a fresh random UUID (line 50)
- Draft to row, with the primary-photo mirror: `Core/EntityGateway/LocalPersistance/CoreDataPerson.swift:70-82`
- New people go to the end: `Core/EntityGateway/LocalPersistance/CoreDataPersonsGateway.swift:53-55`

## Connected to

- **owns:** [person-photo](person-photo.md) (cascade delete)
- **owned-by:** [people-store](people-store.md)
- **joins:** [pinned-people](../widget/pinned-people.md) via `accessToWidget`; [photo-files](photo-files.md) via the three pic ids
- **looks-like-but-is-not:** `WidgetPerson` (render-ready, no photos list), `BackupPerson` (`Core/Entities/BackupPerson.swift:5-35`, Codable copy), `AddPersonParameters` (editor draft)

## If you change this

- **Hits:** `CoreDataPerson` and a new model version ([people-store](people-store.md)); `BackupPerson` and the backup format ([icloud-backup](icloud-backup.md)); the order used by [widget-person-loader](../widget/widget-person-loader.md) and deep links; `GrowingUp/Testing/UITestStore.swift` seeds.
- **Does not hit:** `WidgetPerson`'s fields unless the widget must show the new field; [photo-files](photo-files.md) unless a pic id changes meaning.

## Surfaces

| Surface | Role |
|---|---|
| app presenters, through use cases and `CachePersonsGateway` | read / write |
| widget extension | reads pinned people only |
| iCloud backup | reads (snapshot), writes (restore) |
| analytics | must never see name, birthday or photo (`.macroscope/correctness/correctness.md:58`) |

## See

- Source: [Person.swift](../../../../Core/Entities/Person.swift)

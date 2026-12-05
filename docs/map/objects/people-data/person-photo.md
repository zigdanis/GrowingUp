---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/Entities/PersonPhoto.swift
description: One dated photo on a person's timeline - PersonPhoto / CoreDataPersonPhoto
verified: 2026-12-05
commit: 5acae5fe
---

# Person photo

One photo on a person's timeline, with when it was taken: `PersonPhoto`, stored as a `CoreDataPersonPhoto` row. The editor's working copy is `PersonPhotoDraft`.

## Why this shape

A person can have many photos, each dated to a day, month, year or age, so the app can show the photo from any moment ("time travel"). The **primary** photo is the latest on the timeline; its picture ids are copied onto the [person](person.md) so the widget never needs the timeline. Every attribute of the stored row is optional so the model change stayed a lightweight migration (`migrations/11-photo-timeline.md`).

## Shape

- Fields: `id`, `appPicId`, `originalPicId`, `appPicCrop`, `precision`, `takenDay`, `ageYears`, `source`, `exifDay`, `addedAt` - `Core/Entities/PersonPhoto.swift:3-13`
- When it counts as taken: `anchorDay` by precision, else `addedAt` - `Core/Entities/PersonPhoto.swift:39-58`
- Timeline order, primary, photo on a day: `Core/Entities/PersonPhoto.swift:77-92`
- At most `Constants.photosPerPersonLimit` (24), duplicates dropped: `Core/Entities/PersonPhoto.swift:94-97`, `Core/Constants.swift:18`
- Stored row (days as ISO strings, a row without `id`, `appPicId` or `addedAt` is dropped on read): `Core/EntityGateway/LocalPersistance/CoreDataPersonPhoto.swift:5-36`
- Legacy conversion: a person with `appPicId` and no rows gets one undated row whose `id` equals `appPicId`, on every store load - `Core/EntityGateway/LocalPersistance/CoreDataPerson.swift:84-102`, called at `Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift:64`

## Connected to

- **owns:** references to [photo-files](photo-files.md) (`appPicId`, `originalPicId`)
- **owned-by:** [person](person.md)
- **joins:** [icloud-backup](icloud-backup.md) (`BackupPerson.photos`, format 2)
- **looks-like-but-is-not:** a picture file: one photo names up to two files; `PersonImage` is the in-memory image handle

## If you change this

- **Hits:** `CoreDataPersonPhoto` and a new model version; `BackupPerson.renamingPictures` / `keepingPictures`; the primary-photo mirror in `CoreDataPerson.populate`; the 24-photo cap in restore.
- **Does not hit:** the widget, which reads only the person-level mirror and `widgetPicId`.

## Surfaces

| Surface | Role |
|---|---|
| person editor and viewer | read / write |
| widget | none |
| iCloud backup | read / write |

## See

- Source: [PersonPhoto.swift](../../../../Core/Entities/PersonPhoto.swift)

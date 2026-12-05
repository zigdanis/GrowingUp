---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/EntityGateway/Cache/DiskImageStore.swift
description: Picture files named by UUID in the App Group, plus the memory and thumbnail caches
verified: 2026-12-05
commit: 5acae5fe
---

# Photo files ("pics")

The image files behind every picture: one file per picture UUID at the top level of the [App Group](app-group-container.md), written by `DiskImageStore` (through the Disk library) and read by `ImagesCache`. "Pic" in field names (`appPicId`, `widgetPicId`, `originalPicId`) always means one of these files' UUID.

## Why this shape

A stored picture never changes under its UUID: every new or reframed picture gets a new id, so a name alone proves a cache entry is current and the store can point at files without versioning. The picture the app and widget show is PNG; the uncropped original is HEIC at quality 0.9 (PNG where HEIC is unavailable) so every reframe renders from one lightly-compressed source. Files live outside Core Data so the widget can decode just a thumbnail.

## Shape

- Names: `<uuid>.png` (picture), `<uuid>.heic` (original), `<uuid>.jpg` (**leftover** from earlier releases, read and deleted only) - `Core/Entities/PersonImage.swift:19-36`, `Core/EntityGateway/LocalPersistance/PhotoFileName.swift:5-16`
- Write / delete in the shared container; a save keeps the image in memory for 200 s - `Core/EntityGateway/Cache/DiskImageStore.swift:6-28`, delete at lines 64-81
- Original encoding: `Core/EntityGateway/Cache/OriginalPhotoFile.swift:9-32`
- Reads: full image via memory cache, widget thumbnail at 256 px, PNG-then-JPG fallback - `Core/EntityGateway/Cache/ImagesCache.swift:18-88`
- Tile thumbnails: JPEG in the app's own Caches (not the App Group), purgeable - `Core/EntityGateway/Cache/ThumbnailCache.swift:10-19`
- Ordering of file and record writes (save new files before the row, delete replaced files only after a successful edit): `Core/EntityGateway/Cache/CachePersonsGateway.swift:22-33`, `:44-66`, rule in `.macroscope/correctness/correctness.md:37`
- Main picture at most 1800 px, widget picture at most 480 px: `GrowingUp/Scenes/EditPerson/ImageCapture/CropShape.swift:36-41`

## Connected to

- **owns:** nothing
- **owned-by:** [app-group-container](app-group-container.md)
- **joins:** [person](person.md), [person-photo](person-photo.md), [widget-picture](../widget/widget-picture.md), [icloud-backup](icloud-backup.md) (copies them by SHA-256 name), [preserved-store](preserved-store.md) (links them in)
- **looks-like-but-is-not:** `PersonImage` (the in-memory handle with an optional `UIImage`); `ThumbnailCache` files (derived, disposable)

## If you change this

- **Hits:** `PhotoFileName` (recovery and backup find files by it); `OriginalPhotoFile.names` fallback order; the widget's thumbnail decode; backup digests; `CachePersonsGateway` cleanup.
- **Does not hit:** the Core Data model (it stores only UUID strings); `ThumbnailCache` naming, unless picture ids stop being immutable.

## Surfaces

| Surface | Role |
|---|---|
| app, through `CachePersonsGateway` | read / write / delete |
| widget | reads widget pictures only |
| iCloud backup, recovery | read; restore writes under new UUIDs |

## See

- Source: [DiskImageStore.swift](../../../../Core/EntityGateway/Cache/DiskImageStore.swift)

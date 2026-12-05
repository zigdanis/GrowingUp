---
type: object
cluster: people-data
universe: live
status: verified
entity: Core/Constants.swift
description: The App Group group.pro.ziganshin.aging that the app and widget share
verified: 2026-12-05
commit: 5acae5fe
---

# App Group container

The shared folder `group.pro.ziganshin.aging` that both the app and the widget extension can open; `Constants.appGroupId` in code.

## Why this shape

A widget extension runs in its own sandbox, so the only way it can read the library is a container both targets are entitled to. Everything the widget needs, the [store](people-store.md) and the [photo files](photo-files.md), lives here; everything only the app needs (tile thumbnails, debug backups) does not.

## Shape

- Id: `Core/Constants.swift:13`
- Entitlements, both with `NSFileProtectionCompleteUntilFirstUserAuthentication`: `GrowingUp/Supporting Files/GrowingUp.entitlements:19-22`, `Widget/Widget.entitlements:7-10`
- Store at `Application Support/GrowingUp.sqlite` inside it: `Core/EntityGateway/LocalPersistance/CoreDataStackImplementation.swift:96-105`
- Photo files at its top level: `Core/EntityGateway/Cache/DiskImageStore.swift:6`
- Preserved stores also sit in it: `Core/EntityGateway/LocalPersistance/PreservedStoreLibrary.swift:15-19`

## Connected to

- **owns:** [people-store](people-store.md), [photo-files](photo-files.md), [preserved-store](preserved-store.md) folders
- **owned-by:** the provisioning profile / Apple developer account
- **joins:** both targets' entitlements
- **looks-like-but-is-not:** the iCloud ubiquity container `iCloud.pro.ziganshin.GrowingUp` ([icloud-backup](icloud-backup.md)); the app's private Caches

## If you change this

- **Hits:** `Constants.appGroupId`, both `.entitlements`, the provisioning profiles, every existing install (data stays in the old container: a silent data loss without a migration).
- **Does not hit:** iCloud backups (separate container).

## Surfaces

| Surface | Role |
|---|---|
| app, widget | read / write |
| Apple Developer portal, fastlane signing | owns the identifier (owner must confirm) |

## See

- Source: [Constants.swift](../../../../Core/Constants.swift)

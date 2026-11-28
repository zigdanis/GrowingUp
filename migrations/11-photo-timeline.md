# Migration: per-person photo timeline (`GrowingUpPhotoTimeline` model)

## What changed

- New Core Data model version `GrowingUpPhotoTimeline.xcdatamodel`, now the current version of
  `GrowingUp.xcdatamodeld`. It is a copy of `GrowingUpOriginalPhotos` with a new entity,
  `CoreDataPersonPhoto`, and a to-many `photos` relationship on `CoreDataPerson` (cascade delete;
  inverse `person`, nullify). Every attribute of the new entity is optional:
  - `id`, `appPicId`, `originalPicId` — the photo's identity, its portrait picture and its original;
  - `appPicCrop` — the portrait picture's region of the original, as `PhotoCrop.storedValue`;
  - `precision` (default `none`), `takenDay`, `ageYears` — when it was taken: a day, a month, a year
    (days as `yyyy-MM-dd`), an age in whole years, or undated;
  - `source` (default `unspecified`), `exifDay`, `addedAt` — where the date came from, the capture day
    the photo itself records, and when it was added.
- `CoreDataPerson.appPicId`, `originalPicId` and `appPicCrop` stay, mirrored on every save from the
  primary photo: the latest dated one, or without any the undated one added last. The widget and
  every reader of the main picture keep working unchanged.
- `CachePersonsGateway` stores, keeps and deletes the files of every timeline photo, and deletes a
  file only when no role or photo refers to it any more.
- Backups move to format version 2: each person gains `photos`, every picture of which is written
  and restored under new names like the main picture. Version 1 backups still restore; a version 2
  backup asks an older app for an update.

## Why lightweight migration is enough

Adding an entity, a relationship and optional attributes is an inferable change, so no mapping
model is needed. Existing people get no `CoreDataPersonPhoto` records.

## People saved before this version

No migration step runs at launch. A person without photo records whose `appPicId` is set reads with
that picture as their one undated photo (`PersonPhoto.legacy`: identified by the picture, with its
original and region, added when the person was). Their next save writes it as a record, unchanged.
A save that passes no timeline (`AddPersonParameters.photos == nil`) replaces only the primary photo:
framing it again keeps its identity and date, a new photo starts undated, and no picture removes it.

## How to verify

- Unit tests: `CoreDataPersonsGatewayTests.test_PhotoTimelineUpgradePreservesPeople` migrates a
  `GrowingUpOriginalPhotos` store; `CoreDataPhotoTimelineTests` covers the first save of an upgraded
  person, timeline round trips, the primary-photo mirror and cascade delete; `CachePersonsGatewayTests`
  covers timeline files; `BackupCodecTests` and `CoreDataPeopleBackupGatewayTests` cover version 2
  round trips, version 1 restores and malformed timelines.
- Upgraded install: with people saved by the previous build, install this build over it. Pictures,
  widgets and the mosaic are unchanged; editing a person and saving keeps their photo.

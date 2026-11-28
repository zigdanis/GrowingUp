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
- A timeline keeps at most `Constants.photosPerPersonLimit` (24) photos, each identity once: both
  gateways refuse a 25th with `CoreError.photosLimitReached` before any file or record is written.
- `CachePersonsGateway` stores, keeps and deletes the files of every timeline photo. Adds, edits and
  removals run one at a time, and after each one a file of the person's previous stored state is
  deleted only when no role or photo of anyone in the stored library refers to it any more. A failed
  save removes only the files it wrote itself.
- Backups move to format version 2: each person gains `photos`, every picture of which is written
  and restored under new names like the main picture. Version 1 backups still restore; a version 2
  backup asks an older app for an update. A backup whose primary photo lost its file names the next
  primary photo, on the backup's day, as the main and widget picture, and a restore checks every
  timeline (24 photos, each identity once, ages 0 to 200) before writing any file. Saves check the
  same dates: a photo whose date does not fit its precision, such as an age outside 0 to 200, throws
  `CoreError.invalidPhotoDate` before any file or record is written.

## Why lightweight migration is enough

Adding an entity, a relationship and optional attributes is an inferable change, so no mapping
model is needed. Existing people get no `CoreDataPersonPhoto` records.

## People saved before this version

No migration step runs at launch. A person without photo records whose `appPicId` is set reads with
that picture as their one undated photo (`PersonPhoto.legacy`: identified by the picture, with its
original and region, added when the person was, and `source` `legacy`). Their next save writes it as
a record, unchanged, `legacy` source included.

The `legacy` photo is what the person's page and widget showed before this version, so it keeps
standing for them today: `PersonPhoto.primary` treats it as taken today, when it was added. A photo
dated earlier, such as a baby photo added after the upgrade, never replaces it or the widget circle
framed from it, though it shows when the time ruler scrolls back to its day; an undated photo added
later never replaces it either. A photo dated today and added after it does: the save in which a
newer photo becomes primary (`CoreDataPerson.populate`, and a backup's export or restore through
`BackupPerson.keepingPictures`) writes the legacy photo with `source` `unspecified`
(`PersonPhoto.settlingLegacy`), so it stays an ordinary undated photo and the newer one stays primary
on every later day and across backups. While the editor is open it stays `legacy`, so removing the
new photo before Done brings back exactly what was there. Once the person dates the legacy photo,
or dates it and clears the date again, its `source` is `manual`, `exif` or `unspecified` too, and it
follows the ordinary rules.

A save that passes no timeline (`AddPersonParameters.photos == nil`) replaces only the primary photo:
framing it again keeps its identity and date, a new photo starts undated, and no picture removes it.

## How to verify

- Unit tests: `CoreDataPersonsGatewayTests.test_PhotoTimelineUpgradePreservesPeople` migrates a
  `GrowingUpOriginalPhotos` store; `CoreDataPhotoTimelineTests` covers the first save of an upgraded
  person, timeline round trips, the primary-photo mirror and cascade delete; `CachePersonsGatewayTests`
  covers timeline files; `PersonPhotoTimelineTests` and `CoreDataPhotoTimelineTests` cover a legacy
  photo superseded on one day staying superseded on the next; `BackupCodecTests` and `CoreDataPeopleBackupGatewayTests` cover version 2
  round trips, version 1 restores and malformed timelines.
- Upgraded install: with people saved by the previous build, install this build over it. Pictures,
  widgets and the mosaic are unchanged; editing a person and saving keeps their photo.

# Migration: per-person photo timeline (`GrowingUpPhotoTimeline` model)

- New model version `GrowingUpPhotoTimeline`, now current: a copy of `GrowingUpOriginalPhotos` plus the
  `CoreDataPersonPhoto` entity (all attributes optional) and a to-many `photos` relationship on
  `CoreDataPerson` (cascade delete). Lightweight migration infers it; no mapping model.
- After the store loads, `CoreDataPerson.convertLegacyPictures(in:)` gives every person with an `appPicId`
  and no photo records one undated record with the same picture ids and crop, `id` equal to `appPicId`
  and `addedAt` now. It only touches people without records, so it is safe on every launch. Restoring a
  version 1 backup runs the same conversion.
- `appPicId`, `originalPicId` and `appPicCrop` stay, mirrored on every save from the primary photo, so the
  widget keeps reading them unchanged.
- Backups move to format version 2 (`BackupPerson.photos`); version 1 backups still restore.

Verify: `CoreDataPersonsGatewayTests.test_PhotoTimelineUpgradePreservesPeople` and
`CoreDataPhotoTimelineTests.testTheLaunchConversionMakesAnUpgradedPersonsPictureTheirOnlyPhoto`; on a device,
install this build over the previous one and check that pictures, widgets and the mosaic are unchanged.

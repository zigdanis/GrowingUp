# GrowingUp system map - where each noun lives and what a change hits

A walkable map of the data behind GrowingUp's people and widgets. The code is the source of truth; every card cites it and never replaces it. Built with the icm-architect skill (System map form).

## Go here for

| Task | Open |
|---|---|
| How to walk the map, universes (live / leftover / ghost), the scripts | [CONTEXT.md](CONTEXT.md) |
| Node types, frontmatter, naming | [_meta/schema.md](_meta/schema.md) |
| Understand a noun: person, photo, store, files, App Group, backup, recovery | [objects/people-data/_index.md](objects/people-data/_index.md) |
| Understand a widget noun: pinned people, loader, timelines, widget picture | [objects/widget/_index.md](objects/widget/_index.md) |
| How the widget gets its data, step by step | [processes/widget-refresh.md](processes/widget-refresh.md) |
| "I am changing X, what else moves?" | [effects/CONTEXT.md](effects/CONTEXT.md) |
| Add a card | copy [_templates/object.md](_templates/object.md) |

## Names that collide

One product word, several code names. Read this before grepping.

| Product word | Code names | Card |
|---|---|---|
| a person | `Person` (domain struct), `CoreDataPerson` (stored row), `WidgetPerson` (what a widget draws), `BackupPerson` (what a backup keeps), `AddPersonParameters` (an editor's draft) | [person](objects/people-data/person.md) |
| a photo on the timeline | `PersonPhoto` / `CoreDataPersonPhoto`; `PersonPhotoDraft` in the editor | [person-photo](objects/people-data/person-photo.md) |
| a picture, "pic" | one image file named by a UUID: `appPicId` (main), `widgetPicId` (widget), `originalPicId` (uncropped original); `PersonImage` is the in-memory handle | [photo-files](objects/people-data/photo-files.md) |
| pinned to the widget | `isOnWidget` on `Person`, which is really the `accessToWidget` relationship to the singleton `AccessToWidget` row | [pinned-people](objects/widget/pinned-people.md) |
| the library | the Core Data store `GrowingUp.sqlite` in the App Group | [people-store](objects/people-data/people-store.md) |
| a backup | an iCloud folder with `backup.json` (`BackupDocument`); not a preserved store | [icloud-backup](objects/people-data/icloud-backup.md) |
| an earlier library, recovery | `PreservedStore`; "backup" in `SQLiteStoreBackup` means this, not iCloud | [preserved-store](objects/people-data/preserved-store.md) |
| a migration | a Core Data model version plus a record in `migrations/`; `migrations/07-*.md` is a concurrency discussion, not a data migration | [people-store](objects/people-data/people-store.md) |

---
type: process
universe: live
status: verified
description: How a change in the app reaches the widgets - save, reload, load from the App Group, timeline
verified: 2026-12-05
commit: 5acae5fe
consumes: [../objects/widget/pinned-people.md, ../objects/people-data/people-store.md, ../objects/widget/widget-picture.md]
produces: [../objects/widget/widget-person.md, ../objects/widget/widget-timeline.md]
---

# widget-refresh

How the widgets get their data: the app writes, asks WidgetKit to reload, and the extension reads the shared store on its own.

## Input → Movement → Output

A save in the app (add, edit, remove, reorder, restore) lands in the shared store and photo files. The app asks WidgetKit to reload every timeline; WidgetKit later wakes each provider in the extension process. The provider loads the pinned people and their pictures and returns a timeline of entries plus a reload date.

## Why this shape

The widget runs in a separate process that the app cannot call, so the only channel is the [App Group](../objects/people-data/app-group-container.md) plus a reload request. If the widget cached people itself, a save would not show until its next scheduled reload; if it treated a locked store as empty, it would invite adding someone who already exists.

## Steps

1. The app saves through `CachePersonsGateway` (files before the row) - `Core/EntityGateway/Cache/CachePersonsGateway.swift:22-33`.
2. On success the presenter reloads all timelines, and a backup pass is scheduled with it - `GrowingUp/Presentation/PeoplePresenter.swift:51-53`, calls at `:177`, `:318`, `:358`; `GrowingUp/Presentation/PeoplePresenter+ICloudBackup.swift:4-6`.
3. WidgetKit calls `getTimeline` on `AgeWidgetProvider` or `LockScreenWidgetProvider` - `Widget/AgeWidgetProvider.swift:31-36`, `Widget/LockScreenWidgetProvider.swift:26-30`.
4. The loader opens the shared stack (which may run load-time repair) and fetches the pinned people in mosaic order - `Widget/WidgetPersonLoader.swift:18-36`.
5. It decodes each widget picture at 256 px into a `WidgetPerson` - `Widget/WidgetPersonLoader.swift:38-45`.
6. The entry builder picks dates where text changes, or a 15-minute retry if the store was unavailable - `Widget/AgeEntry.swift:19-28`, `Widget/LockScreenEntry.swift:16-30`.

## If you change this

- **Hits:** any new save path must call `reloadWidgets()` or widgets go stale until their next scheduled reload (`.macroscope/correctness/correctness.md:39`).
- **Does not hit:** iCloud backup timing, which has its own scheduler.

## Surfaces

| Surface | Role |
|---|---|
| app presenters | trigger |
| WidgetKit | schedules |
| widget extension | reads |

## See

- Objects: [pinned-people](../objects/widget/pinned-people.md), [widget-person-loader](../objects/widget/widget-person-loader.md), [widget-timeline](../objects/widget/widget-timeline.md)
- Source: [WidgetPersonLoader.swift](../../../Widget/WidgetPersonLoader.swift)

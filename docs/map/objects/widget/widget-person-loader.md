---
type: object
cluster: widget
universe: live
status: verified
entity: Widget/WidgetPersonLoader.swift
description: Reads pinned people and their widget pictures from the shared store; loaded / nobodyPinned / unavailable
verified: 2026-12-05
commit: 5acae5fe
---

# Widget person loader

The widget's only door to the library: `WidgetPersonLoader` reads the pinned people from the shared [store](../people-data/people-store.md), decodes their [widget pictures](widget-picture.md), and returns a `WidgetLoadResult`.

## Why this shape

A failed read is not "nobody pinned": before the first unlock after a restart the store is locked, and showing "add someone" then would be wrong. So the result has three states, and only `nobodyPinned` invites adding a person. A picture that fails to load drops only that picture, never the person. Logs carry only error domain and code, never a name or birthday.

## Shape

- Live wiring: `CoreDataPersonsGateway` on the shared stack, `ImagesCache.loadWidgetImage` - `Widget/WidgetPersonLoader.swift:18-24`
- `load(limit:)`: fetch, sort by mosaic order, take the first `limit`, decode pictures - `Widget/WidgetPersonLoader.swift:27-46`
- `loadFirst()` for the Lock Screen: `Widget/WidgetPersonLoader.swift:49-51`
- Three states: `Widget/WidgetLoadResult.swift:5-22`
- Privacy-safe logging: `Widget/WidgetPersonLoader.swift:12`, `:53-60`

## Connected to

- **owns:** nothing
- **owned-by:** the two providers in [home-and-lock-screen-widgets](home-and-lock-screen-widgets.md)
- **joins:** [pinned-people](pinned-people.md), [widget-picture](widget-picture.md), [widget-person](widget-person.md)
- **looks-like-but-is-not:** `CachePersonsGateway` (the app's read-write path; the widget never writes, except the store's own load-time repair)

## If you change this

- **Hits:** both providers' timelines (an `unavailable` result drives the 15-minute retry in [widget-timeline](widget-timeline.md)); the app's widget hint and UI-test preview, which call `load(limit:)`.
- **Does not hit:** the store schema; the mosaic.

## Surfaces

| Surface | Role |
|---|---|
| `AgeWidgetProvider`, `LockScreenWidgetProvider` | call |
| `GrowingUp/Presentation/PeoplePresenter+WidgetHint.swift:55`, `GrowingUp/Testing/UITestWidgetPreview.swift:60` | call from the app |

## See

- Source: [WidgetPersonLoader.swift](../../../../Widget/WidgetPersonLoader.swift)

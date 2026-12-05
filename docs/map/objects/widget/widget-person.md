---
type: object
cluster: widget
universe: live
status: verified
entity: Widget/WidgetPerson.swift
description: What a widget draws for one person - id, name, birthday, a ready tile picture
verified: 2026-12-05
commit: 5acae5fe
---

# Widget person

What a widget draws for one pinned person: `WidgetPerson`, built from a [`Person`](../people-data/person.md) by [the loader](widget-person-loader.md). Widget target only.

## Why this shape

Widgets render under tight memory and time budgets, so the picture (photo or monogram, with legibility scrims) is composed once at load and every tile reuses it. It carries no photos list and no store objects.

## Shape

- Fields: `id`, `index`, `name`, `birthday`, `tilePicture` - `Widget/WidgetPerson.swift:4-11`
- Picture composed at init, monogram when there is no image: `Widget/WidgetPerson.swift:17-23`
- Tap target `growingup-app://?personID=<uuid>`: `Widget/WidgetPerson.swift:13-15`; used by `Widget/AgeWidgetContentView.swift:30`, `:47` and `Widget/LockScreenWidgetContentView.swift:16`
- **ghost:** `index` is set (`Widget/WidgetPersonLoader.swift:43`) but no widget code reads it; links now carry the id. The app still accepts the **leftover** `personIndex` link (`GrowingUp/Presentation/PeoplePresenter.swift:204-209`).

## Connected to

- **owns:** its composed `tilePicture`
- **owned-by:** `AgeEntry` / `LockScreenEntry` in [widget-timeline](widget-timeline.md)
- **joins:** [widget-picture](widget-picture.md)
- **looks-like-but-is-not:** [person](../people-data/person.md), `BackupPerson`

## If you change this

- **Hits:** the loader's mapping; tile and Lock Screen views; sample people in both providers; `GrowingUp/Testing/UITestWidgetPreview.swift` and the widget hint, which build entries in the app.
- **Does not hit:** the store or `Person`.

## Surfaces

| Surface | Role |
|---|---|
| widget views | read |
| app widget hint and UI-test preview | build |

## See

- Source: [WidgetPerson.swift](../../../../Widget/WidgetPerson.swift)

---
type: object
cluster: widget
universe: live
status: verified
entity: Core/EntityGateway/LocalPersistance/AccessToWidget.swift
description: Who the widgets show - isOnWidget, really the AccessToWidget singleton, at most 6
verified: 2026-12-05
commit: 5acae5fe
---

# Pinned people

The people a person chose to show on widgets. The product says "pinned"; `Person.isOnWidget` says it in the domain; in the store it is the `accessToWidget` relationship from `CoreDataPerson` to a single `AccessToWidget` row, whose `widgetPersons` are the pinned set.

## Why this shape

A singleton row with a to-many relationship let the 2019 model cap the set at six (`maxCount="6"`) inside Core Data itself. The cap still matters: a large widget has six tiles. Since PR #179 the library has no total-people limit, but the pin limit stays.

## Shape

- Singleton fetch-or-create: `Core/EntityGateway/LocalPersistance/AccessToWidget.swift:27-49`
- `isOnWidget == (accessToWidget != nil)`: `Core/EntityGateway/LocalPersistance/CoreDataPerson.swift:33-35`
- Set on add and edit: `Core/EntityGateway/LocalPersistance/CoreDataPersonsGateway.swift:56-58`, `:124-126`; read sorted by mosaic order: `:90-109`
- The limit of 6 lives in five places: model `maxCount="6"` (`GrowingUpPhotoTimeline.xcdatamodel/contents:4`); `Constants.widgetPeopleLimit` (`Core/Constants.swift:17`); the editor's check (`GrowingUp/Presentation/PersonEditorPresenter.swift:155`, `:177-178`); restore (`Core/EntityGateway/LocalPersistance/CoreDataPeopleBackupGateway.swift:101`); the error text "more than 6" and its detection by matching `"widgetPersons"` in a Core Data message (`Core/CoreError.swift:45-53`). Widget gallery copy says "up to six" (`Widget/GrowingUpWidget.swift:22`).

## Connected to

- **owns:** nothing
- **owned-by:** [people-store](../people-data/people-store.md)
- **joins:** [person](../people-data/person.md); read by [widget-person-loader](widget-person-loader.md)
- **looks-like-but-is-not:** the widget's per-family count (1 / 3 / 6, in [home-and-lock-screen-widgets](home-and-lock-screen-widgets.md)); the removed total-people limit

## If you change this

- **Hits:** all five limit sites above together, plus a new model version for `maxCount`; `GrowingUp/Testing/UITestStore.swift` seeds (`.sixPinned`); the gallery description in both locales; `.macroscope/correctness/correctness.md:38`.
- **Does not hit:** the mosaic or the number of people in the library.

## Surfaces

| Surface | Role |
|---|---|
| person editor ("Show on widget") | write |
| widgets | read |
| restore | write, capped |

## See

- Source: [AccessToWidget.swift](../../../../Core/EntityGateway/LocalPersistance/AccessToWidget.swift)

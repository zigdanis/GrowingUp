---
type: object
cluster: widget
universe: live
status: verified
entity: Widget/GrowingUpWidgetBundle.swift
description: The two widgets - Home Screen (1/3/6 tiles by size) and Lock Screen (first pinned person)
verified: 2026-12-05
commit: 5acae5fe
---

# Home Screen and Lock Screen widgets

The two widgets the extension ships, in `GrowingUpWidgetBundle`: the Home Screen widget `GrowingUpWidget` with `AgeWidgetProvider`, and the Lock Screen widget `GrowingUpLockScreenWidget` with `LockScreenWidgetProvider`.

## Why this shape

Different surfaces, different budgets: Home Screen tiles show photos and several people; the Lock Screen is a monochrome rectangle with one person's name, age and next birthday. They share the [loader](widget-person-loader.md) and the mosaic order, so "first pinned person" means the same in both.

## Shape

- Bundle: `Widget/GrowingUpWidgetBundle.swift:4-10`
- Home: kind `Constants.homeScreenWidgetKind`, small / medium / large / extra large, no content margins - `Widget/GrowingUpWidget.swift:12-25`; kind at `Core/Constants.swift:16`
- People per size: small 1, medium 3, otherwise `widgetPeopleLimit` (6) - `Widget/AgeWidgetProvider.swift:46-52`
- Lock Screen: kind `pro.ziganshin.GrowingUp.LockScreenWidget` (literal, not in `Constants`), `accessoryRectangular` only - `Widget/GrowingUpLockScreenWidget.swift:12-23`; first pinned person - `Widget/LockScreenWidgetProvider.swift:26-30`
- Gallery placeholders use fixed sample people, not the library: `Widget/AgeWidgetProvider.swift:57-71`, `Widget/LockScreenWidgetProvider.swift:36-40`

## Connected to

- **owns:** the providers
- **owned-by:** the `Widget` extension target
- **joins:** [widget-timeline](widget-timeline.md), [widget-person-loader](widget-person-loader.md)
- **looks-like-but-is-not:** the in-app widget hint and widget guide, which render previews in the app

## If you change this

- **Hits:** the widget kinds (renaming one removes installed widgets from home screens; the app looks up the Home kind to tell whether one is installed, `GrowingUp/WidgetHint/InstalledWidgetLookup.swift:10`); per-size counts against [pinned-people](pinned-people.md); App Store widget screenshots.
- **Does not hit:** the store or backups.

## Surfaces

| Surface | Role |
|---|---|
| WidgetKit, Home Screen, Lock Screen, StandBy | host |
| app widget hint | reads installed kinds |

## See

- Source: [GrowingUpWidgetBundle.swift](../../../../Widget/GrowingUpWidgetBundle.swift)

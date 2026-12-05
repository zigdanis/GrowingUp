---
type: object
cluster: widget
universe: live
status: verified
entity: Core/AgeTimelineSchedule.swift
description: When a widget refreshes - entries only where its text changes, plus a 15-minute retry when the store is locked
verified: 2026-12-05
commit: 5acae5fe
---

# Widget timeline and refresh schedule

When widgets redraw: `AgeEntry` (Home Screen) and `LockScreenEntry` (Lock Screen) timelines, with dates from `AgeTimelineSchedule` and `LockScreenSchedule`, and `WidgetRetrySchedule` when the store could not be read.

## Why this shape

WidgetKit cannot refresh every second and rations reloads, so a timeline holds an entry only at instants where some text changes: every minute for a newborn, midnight and monthly anniversaries for an adult, local midnight always (birthday captions follow calendar days). The reload date is the first change after the last entry, never `now`. A locked store asks again after 15 minutes instead of waiting days for the next age change.

## Shape

- Next change and entry dates (Home: up to 60 entries within 24 h): `Core/AgeTimelineSchedule.swift:23-49`
- Home timeline, retry on `unavailable`: `Widget/AgeEntry.swift:19-28`
- Lock Screen: up to 14 entries within 7 days, cut at one day old for a newborn counting hours: `Core/LockScreenSchedule.swift:6-31`, `Widget/LockScreenEntry.swift:12-30`
- `nobodyPinned` on the Lock Screen checks again at the next midnight: `Widget/LockScreenEntry.swift:23-24`
- Retry interval 15 min: `Widget/WidgetRetrySchedule.swift:10-16`
- Out-of-band reload: the app calls `WidgetCenter.shared.reloadAllTimelines()` after changes - `GrowingUp/Presentation/PeoplePresenter.swift:51`

## Connected to

- **owns:** the entry dates
- **owned-by:** the providers in [home-and-lock-screen-widgets](home-and-lock-screen-widgets.md)
- **joins:** [widget-person-loader](widget-person-loader.md) (its result picks the branch); `AgeSummary` and `LockScreenText` (what text changes when)
- **looks-like-but-is-not:** the app's own live age display, which ticks on screen and needs no schedule

## If you change this

- **Hits:** WidgetKit's daily reload budget; tile and Lock Screen text units (`PersonTileContent.finestUnit`, `LockScreenText.finestUnit`) must match the schedule's finest unit or text goes stale; `.macroscope/correctness/correctness.md:46`.
- **Does not hit:** who is shown, or their pictures.

## Surfaces

| Surface | Role |
|---|---|
| WidgetKit | reads entries and reload policy |
| app | forces reload after edits |

## See

- Source: [AgeTimelineSchedule.swift](../../../../Core/AgeTimelineSchedule.swift)

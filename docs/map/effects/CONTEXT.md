# effects - which cards to open before a change

A catalog: find the change, open the cards it names, follow their "If you change this". It holds no waterfalls; if this table and a card disagree, fix the card.

## Inside the tree

| If you are changing | Open |
|---|---|
| a field on a person (add, rename, retype) | [person](../objects/people-data/person.md), [people-store](../objects/people-data/people-store.md), [icloud-backup](../objects/people-data/icloud-backup.md) |
| photo dates, the timeline, the 24-photo cap | [person-photo](../objects/people-data/person-photo.md), [icloud-backup](../objects/people-data/icloud-backup.md) |
| the Core Data model or a migration | [people-store](../objects/people-data/people-store.md), [preserved-store](../objects/people-data/preserved-store.md), then the noun whose field moves |
| how pictures are named, encoded, cached or deleted | [photo-files](../objects/people-data/photo-files.md), [widget-picture](../objects/widget/widget-picture.md) |
| the App Group or entitlements | [app-group-container](../objects/people-data/app-group-container.md) |
| backup format, restore rules | [icloud-backup](../objects/people-data/icloud-backup.md), [person](../objects/people-data/person.md) |
| what happens when the store cannot open | [preserved-store](../objects/people-data/preserved-store.md), [people-store](../objects/people-data/people-store.md) |
| who is pinned, the pin limit of 6 | [pinned-people](../objects/widget/pinned-people.md), [home-and-lock-screen-widgets](../objects/widget/home-and-lock-screen-widgets.md) |
| mosaic order | [person](../objects/people-data/person.md), [widget-person-loader](../objects/widget/widget-person-loader.md) |
| what a widget shows or how it loads | [widget-person](../objects/widget/widget-person.md), [widget-person-loader](../objects/widget/widget-person-loader.md), [widget-refresh](../processes/widget-refresh.md) |
| when widgets refresh | [widget-timeline](../objects/widget/widget-timeline.md) |
| the widget's photo or its framing | [widget-picture](../objects/widget/widget-picture.md), [photo-files](../objects/people-data/photo-files.md) |
| widget sizes, kinds, adding a widget | [home-and-lock-screen-widgets](../objects/widget/home-and-lock-screen-widgets.md) |

## Outside consumers

Things outside `docs/map/` that depend on these nouns and break silently: no card links in from them. Found by search; **the owner must confirm the list and add what search cannot see** (Apple Developer portal, App Store Connect, scheduled jobs, other repos, agent configs).

| Consumer | Depends on | Card |
|---|---|---|
| `GrowingUp/Supporting Files/GrowingUp.entitlements`, `Widget/Widget.entitlements` | App Group id, iCloud container id | [app-group-container](../objects/people-data/app-group-container.md), [icloud-backup](../objects/people-data/icloud-backup.md) |
| Provisioning profiles and the Apple Developer portal (fastlane signing in `fastlane/`) | App Group and iCloud container identifiers | [app-group-container](../objects/people-data/app-group-container.md) |
| `.macroscope/correctness/correctness.md:36-39`, `:46`, `:58` (automated PR review rules) | App Group, file/record write order, pin limit and per-size counts, minute refresh, no personal data in analytics | [pinned-people](../objects/widget/pinned-people.md), [photo-files](../objects/people-data/photo-files.md) |
| `docs/features/analytics.md`, `GrowingUp/Supporting Files/PrivacyInfo.xcprivacy` | what person data may leave the device | [person](../objects/people-data/person.md) |
| App Store screenshots: `.agents/skills/app-store-screenshots/SKILL.md`, `scripts/run-local-app-store-screenshots.py`, `docs/app-store-demo-photos/` | demo people seeded by `UITestStore`, widget sizes | [people-store](../objects/people-data/people-store.md), [home-and-lock-screen-widgets](../objects/widget/home-and-lock-screen-widgets.md) |
| CI: `scripts/ci-scope.py`, `.github/workflows/ci.yml` | which paths skip the iOS build (why this map is `.md` only) | none |
| Installed widgets on users' devices | the widget `kind` strings and the `personID` / `personIndex` link format | [home-and-lock-screen-widgets](../objects/widget/home-and-lock-screen-widgets.md), [widget-person](../objects/widget/widget-person.md) |
| Existing users' stores and iCloud backups | every past model version and backup format 1 and 2 | [people-store](../objects/people-data/people-store.md), [icloud-backup](../objects/people-data/icloud-backup.md) |

**Drift found:** `.macroscope/correctness/correctness.md:38` says pinned people are ordered by `createdDate`; the code orders by `displayOrder`, then `createdDate` (`Core/Entities/Person.swift:112-116`). The code wins; the review rule is stale.

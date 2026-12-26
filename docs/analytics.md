# Analytics and crash reporting

GrowingUp records anonymous product events with [PostHog](https://posthog.com) and crashes, hangs and
handled failures with [Sentry](https://sentry.io). Both run behind one `AnalyticsGateway` that the
composition root (`AppComposition` → `SceneConfigurator`) owns; presenters talk to the gateway, never
to an SDK.

## What is recorded

The app is about children and other loved ones, so events carry categories, flags and counts only.
A person's name, birthday, age, photo and anything a widget shows are never part of an event, a
breadcrumb or a crash report, and nothing reveals a birthday by its timing (no "birthday today"
event). The catalog lives in `GrowingUp/Analytics/AnalyticsEvent.swift`; `AnalyticsEventTests` keeps
every name, key and text value a snake_case word.

| Event | Properties | Fires when |
|-------|------------|------------|
| `person_viewed` | `source` tile/widget/swipe | The viewer shows a person: a mosaic tile, a widget link, or a swipe (or VoiceOver next/previous) to a neighbour |
| `widget_link_opened` | `target` person/add_person/choose_people | A Home or Lock Screen widget opened the app: a person's tile, or an empty widget's link, which opens a new person in an empty library (`add_person`) and the "On widget" sheet otherwise (`choose_people`). The empty widget's link counts once the people load, so a failed load counts nothing |
| `widget_people_opened` | `source` widget/settings, `people_count`, `pinned_count` | The "On widget" sheet opened from an empty widget's link or Settings, with `pinned_count` of `people_count` people on the widgets |
| `widget_people_closed` | `source`, `pinned_before`, `pinned_after` | The "On widget" sheet closed; how many people were on the widgets when it opened and are stored there now. Turning someone on says nothing about whether a widget is installed |
| `person_editor_opened` | `mode` create/edit, `source` add_button/widget/viewer | The in-place edit mode opens |
| `person_editor_closed` | `mode`, `outcome` saved/cancelled/removed/replaced | The edit mode ends through Done, Cancel or Remove, or a widget link or new session takes the cover over |
| `birthday_picker_opened` | `field` date/time | The date or time card opens |
| `photo_picked` | `source` photos/camera | A newly picked photo is framed and placed |
| `photos_imported` | `count` | Several photos picked at once in the system picker were added, framed centred; `count` is how many landed |
| `photo_removed` | – | Remove in the photo menu |
| `photo_reframed` | – | Done applies a pinch or drag of the photo |
| `widget_picture_framed` | – | The widget circle is framed separately |
| `person_saved` | `mode`, `has_photo`, `photo_changed`, `has_birth_time`, `on_widget`, `celebrates_birthdays`, `people_count`, `widget_people_count` | A person is stored |
| `person_removed` | `people_count` | A person is removed |
| `people_reordered` | `people_count` | A new mosaic order is stored |
| `review_prompt_requested` | `active_days`, `days_since_first_active`, `viewer_visits`, `people_with_photo_count`, `request_number` | The app asked iOS for the App Store rating sheet; iOS decides whether it shows ([rating prompt](rating-prompt.md)) |
| `preserved_data_exported` | – | The archive of a library that store recovery preserved is ready in the share sheet; the person decides where it goes |
| `data_exported` | `people_count` | "Export all data" wrote the whole library to a zip that is ready in the share sheet; the person decides where it goes |
| `data_restored` | `source` file/icloud, `people_added`, `people_already_present`, `into_empty_library` | A confirmed restore finished, from a picked file or a backup in iCloud (Settings or the empty mosaic's offer); it only ever adds people the library lacks |
| `icloud_backup_toggled` | `is_on` | The iCloud backup switch in Settings was turned on or off |
| `widget_hint_shown` | `shown_launches` | The mosaic shows the Home Screen widget hint on this launch, counted once per launch ([widget hint](widget-hint.md)) |
| `widget_hint_opened` | `shown_launches` | The widget hint was tapped and the "GrowingUp widgets" sheet opened |
| `widget_hint_dismissed` | `shown_launches` | × closed the widget hint |
| `mosaic_pictures_loaded` | `people_count`, `cached_count`, `decoded_count`, `monogram_count`, `duration_ms` | Once per launch, when the first load of the mosaic's tile pictures completes: how many came ready from the on-disk thumbnail cache, were decoded from the full-size picture or show a monogram (no photo, or none loaded), and the milliseconds from the start of that load to the last tile's picture. A load superseded by a newer one (or cancelled) before its end is folded into the one that completes |

PostHog adds its own `Application Installed / Updated / Opened / Backgrounded` events and, to every
event, its anonymous installation ID, device model and screen size, OS and app version, language,
time zone, network type and `$is_testflight`. A `beforeSend` hook adds `app_environment`
(debug/production) to every event, the lifecycle events setup itself captures included; the counts
are super properties registered once the people load: `people_count`,
`widget_people_count`. TestFlight and App Store installs share
`production`; filter them with PostHog's own `$is_testflight` property and Sentry's `app.build_type`
context (`test` for TestFlight, `app store`). The same counts travel to Sentry
as the `app_state` context, and every product event becomes a Sentry breadcrumb.

Handled failures (`AnalyticsFailure`) go to Sentry only, tagged with `operation`: `load_people`,
`save_order`, `load_widget_people`, `save_person`, `remove_person`, `load_photo`, and for libraries that
store recovery set aside: `recover_store` (once per preserved library; the error is only the cause's category,
the Core Data code such as `NSCocoaErrorDomain 134100`, or `pro.ziganshin.GrowingUp.PreservedStore` 0 for unknown and
1 for an interrupted recovery), `preserve_photos`, `read_preserved_data`, `export_preserved_data` and `delete_preserved_data`; for backups: `export_data`, `import_data` (a picked file that could not be read for a reason other than not being a backup), `restore_backup`, and for the iCloud backup `read_backup` (the library could not be read for a backup) and `write_backup` (the backup could not be written to iCloud), each once per launch, and `delete_backup` (a backup could not be deleted from iCloud). A backup in iCloud that could not be loaded, as with a photo iCloud could not download, is explained to the person and not reported. Only the error's
domain, code and Swift type travel (`AnalyticsFailure.sanitizedError`): a Core Data error can carry
the failing record, and a `CoreError` message can quote one. A `CoreError` keeps the domain and code
of the error it wraps (`underlyingDomain`, `underlyingCode`), so different causes stay apart. The errors underneath a
failure (`AnalyticsFailure.causes`: its underlying and detailed errors and the SQLite result code Core Data attaches)
travel the same way, as `domain code`: the nearest as the `cause` tag, all of them in the `causes` context. A failed
migration (`NSCocoaErrorDomain 134110`) says why only there. Cancellation and the six-person widget
limit, which the alert explains, are not reported.

Switched off on purpose:

- PostHog: every swizzling integration (`enableSwizzling = false`): screen views, element and SwiftUI
  autocapture, rage clicks (they read element text), session replay, surveys, push. Also GeoIP
  enrichment (`disableGeoIp`), crash autocapture (Sentry owns crashes), feature flags and person
  profiles; the app never calls `identify`. PostHog still receives the request's IP address: turn on
  Project settings → "Discard client IP data" so it is not stored.
- Sentry: automatic breadcrumbs (they record view titles and accessibility labels, which name
  people), swizzling (view, tap and network tracking), screenshots, view hierarchies and default PII
  (IP address, device name). Tracing, profiling and replay stay off (no sample rates are set). Turn
  on Settings → Security & Privacy → "Prevent Storing of IP Addresses" as well.
- Sentry crash text: a `beforeSend` hook (`SentryCrashReportingGateway.scrubbed`) removes an
  exception's value and mechanism description, Swift `crash_info_messages` and the `user info`
  context from every report except handled failures, whose sanitized value it keeps. An exception's
  reason, a runtime message, a string Sentry reads from memory near the crash or its `userInfo` can
  each hold a name; the type, mechanism and symbolicated stack are what explain a crash. A hang report
  also keeps its value, which is only the duration iOS measured.

## Hangs

iOS measures hangs and Sentry sends them as `MXHangDiagnostic` events (mechanism `mx_hang_diagnostic`),
through `enabledDiagnosticReports = [.hang]`. A report holds call stacks, the duration and the app, OS and
device versions. The raw MetricKit report, which adds the device's region and the app's signposts, stays off.

Sentry's own app hang reports are off (`enableAppHangTracking = false`). Their detector starts in
`GrowingUpApp.init`, before `UIApplication` exists, and in a Release build takes a background launch for a
foreground one, so a suspended process could come back as "Fatal App Hang" with an idle main thread
([getsentry/sentry-cocoa#10161](https://github.com/getsentry/sentry-cocoa/issues/10161),
[#224](https://github.com/zigdanis/GrowingUp/issues/224)). Sentry recommends MetricKit instead and removes the
tracker in version 10. Until then the detector still runs for watchdog termination tracking, which sends no
`WatchdogTermination` event when the app died during a hang it saw.

What this costs: iOS decides which hangs it reports and may deliver one only on a later launch, a report from an earlier
run has no breadcrumbs or `app_state`, and a hang that ends with iOS killing the app has no Sentry event at all.
Look for those kills (`0x8badf00d`) in Xcode Organizer.

## The widget

The widget extension links neither SDK and reports nothing. It renders exactly the data that must
not leave the device, runs in short-lived processes under a tight memory budget, and its taps are
already counted: a widget link opens the app, which records `widget_link_opened`. Widget crashes
reach Apple's crash reports in Xcode Organizer from users who share analytics with developers.

## When nothing is sent

- The Simulator, unit tests (XCTest variables) and every launch with a `GROWINGUP_` environment
  variable (UI journeys, App Store captures, widget previews) never start the SDKs. UI-test launches
  also use the silent `NoopAnalyticsGateway`.
- Debug builds additionally log every call to the unified log (`subsystem pro.ziganshin.GrowingUp`,
  category `Analytics`). A Debug build on a real device does report, tagged
  `app_environment = debug`, so a run from Xcode can be checked in PostHog and Sentry; filter it out
  of product dashboards.
- An empty key leaves that service off.

There is no in-app switch by design: the data is anonymous.

## Keys

The keys are public client identifiers and live in the `GrowingUp` target build settings, Debug and
Release, exposed through `GrowingUp/Supporting Files/Info.plist`:

| Build setting | Info.plist key | Value |
|---------------|----------------|-------|
| `POSTHOG_API_KEY` | `PostHogAPIKey` | Project API key (`phc_…`) of the GrowingUp project, in its own free PostHog organization (EU Cloud) |
| `POSTHOG_HOST` | `PostHogHost` | `https://eu.i.posthog.com`; empty also means EU |
| `SENTRY_DSN` | `SentryDSN` | DSN of the `growingup` project (renamed from `apple-ios` on 2026-12-19; the DSN did not change) in the `denis-ganshin` Sentry organization (EU, Frankfurt) |

The packages (`posthog-ios`, `sentry-cocoa`) are pinned to "up to next major" ranges and resolved
through the tracked `Package.resolved`, so release builds use the same versions.

## Crash symbols

The TestFlight workflow keeps the archive's dSYMs as the `dsyms-RUN_ID-ATTEMPT` artifact for 90 days
and uploads them to Sentry whenever a `deploy` or `resume` run archived a build, even if a later
distribution step failed. Both steps are non-blocking (`continue-on-error`, a 10-minute timeout for
the upload): a Sentry outage or an expired token shows as a failed step but never fails a release
that reached Apple. It downloads the pinned `sentry-cli` release binary and checks its
SHA-256 before running it. It needs, in the `testflight` environment:

- secret `SENTRY_AUTH_TOKEN`, an organization token of `denis-ganshin` (`org:ci`);
- variables `SENTRY_ORG` (`denis-ganshin`) and `SENTRY_PROJECT` (`growingup`).

Without them it prints a skip notice and the release continues.

A build released from a Mac (`scripts/testflight deploy local`, or `resume local`) uploads its dSYMs
the same way, with the same pinned `sentry-cli` (`scripts/sentry_symbols.py` holds the version and
checksum for both). It reads `SENTRY_ORG` and `SENTRY_PROJECT` from the `testflight` environment and
the token from the SOPS vault, `growingup/sentry-auth-token` (an `org:ci` organization token of
`denis-ganshin`, like the GitHub secret). A failed or impossible upload never fails a release that
reached Apple, but it ends with a warning naming the cause and the kept dSYMs. Retry it with
`scripts/testflight symbols RELEASE_ID`, which uploads the dSYMs of a local release's archive in
`~/Library/Application Support/GrowingUp/releases/RELEASE_ID/`.

## App Store privacy

`GrowingUp/Supporting Files/PrivacyInfo.xcprivacy` declares what the app collects; the SDKs ship
their own manifests. App Store Connect → App Privacy must say the same, and the privacy policy at
<https://ziganshin.pro/growing-up/privacy-policy> must describe it:

- Data collection: **Yes**.
- **Identifiers → Device ID** (the random installation IDs PostHog and Sentry create): Analytics; not
  linked to the user; not used for tracking.
- **Usage Data → Product Interaction** (the events above): Analytics; not linked; no tracking.
- **Diagnostics → Crash Data, Performance Data** (crashes, hangs, crash-free sessions) and **Other
  Diagnostic Data** (handled failures): App Functionality; not linked; no tracking.
- Nothing else: no contact info, location, photos, user content or health data leaves the device.

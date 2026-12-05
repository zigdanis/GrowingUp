# docs - what each shelf holds

A catalog: it points down and holds no content. Open the shelf for the task, not the whole folder.

| Shelf | Holds | Read it when |
|---|---|---|
| [features/](features/) | how a shipped feature works and why: [analytics](features/analytics.md), [rating prompt](features/rating-prompt.md), [widget hint](features/widget-hint.md) | changing that feature |
| [map/](map/AGENTS.md) | System map: object cards for people data and widgets, and what a change hits | before editing data, storage, backup or widgets |
| `plans/` | dated specs and reports of one change (`YYYY-MM-DD-name.md`); history, not current behavior | tracing why a past change looks the way it does |
| `design-proposals/` | dated design rounds as HTML, each with a `README.md` verdict | changing a screen that went through a proposal |
| `releases/` | TestFlight notes, one EN/RU JSON per release | writing the next release notes |
| `app-store-*`, `app-store-demo-photos/` | App Store screenshot and listing records | changing store screenshots or the listing |

## Held in place

The `app-store-*` files and `concurrency-migration-plan.html` stay at this level on purpose. Committed capture metadata in `marketing/app-store/` pins the demo photos by path and hash, scripts and the `app-store-screenshots` skill read the other files by path, and `migrations/07-concurrency-direction.md` links the plan. Moving them would rewrite provenance records and send the change through the macOS CI.

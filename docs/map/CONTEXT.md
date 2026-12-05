# How to walk the map

One job: say how to read this map without loading all of it, and which deliberate breaks of the ICM defaults it carries.

## Walk

1. Start at [AGENTS.md](AGENTS.md); its name table answers "what does this word mean in code".
2. Open one cluster's `_index.md`, then only the cards you need. Never load a whole `objects/` folder.
3. Before an edit, open [effects/CONTEXT.md](effects/CONTEXT.md) and the cards it names.
4. Trust a card only as far as its `status`: `verified` cites `path:line` checked at the commit in its frontmatter; `stale` or `stub` means read the source first. If a card and the code disagree, the code wins: fix the card.

## Universes

| Universe | Meaning here | Examples |
|---|---|---|
| **live** | In force; implement and cite against it. | `Person`, the `GrowingUpPhotoTimeline` model, `WidgetPersonLoader` |
| **leftover** | Still present, no longer the main path. Touch only when that path is in scope. | the person-level `appPicId` / `originalPicId` / `appPicCrop` (mirrored from the primary photo for the widget and old backups), `.jpg` picture files, the `personIndex` widget link, older model versions |
| **ghost** | Named but not wired. Do not build on it. | `WidgetPerson.index` (set, never read), `Constants.openPersonNotification` and `Constants.widgetBundle` (no readers) |

## Not mapped yet

Screens (`GrowingUp/Presentation/`, `Scenes/`), analytics, haptics, the widget guide and hint, the review prompt. Only two clusters exist: people data and widgets.

## Regenerating the indexes

`_index.md` files are generated; never edit them by hand. The scripts come from the icm-architect skill (`scripts/index.py`, `scripts/links.py`), not from this repo. From the repository root, with the skill cloned at `$ICM`:

```sh
python3 -I "$ICM/scripts/index.py" docs/map/objects/people-data docs/map/objects/widget
python3 -I "$ICM/scripts/links.py" docs/map
```

The generated header says `_tools/index.py`; read it as the skill's `scripts/index.py`.

## Deliberately broken invariants

- **No `_tools/` folder (invariant 10).** Everything under `docs/` must be `.md` or `.html`: `scripts/ci-scope.py` lets only those skip the macOS build, so a vendored `.py` here would send every map edit through the full iOS CI. The scripts run from the skill's clone instead, with the commands above.
- **Name collisions sit in [AGENTS.md](AGENTS.md), not here.** The System map walk test asks that the entry file alone explain colliding names; it is the one table of content the entry file carries.
- **Cards carry `description`, `verified` and `commit` in frontmatter**, beyond the skill's object template, so the generated index shows a one-line summary and each verified card names what it was checked against. See [_meta/schema.md](_meta/schema.md).

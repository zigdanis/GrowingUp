# Schema - the closed set of node types and fields

## Node types

| `type` | Where | Is |
|---|---|---|
| `object` | `objects/<cluster>/*.md` | a noun: a type, a stored record, a file kind, a container |
| `process` | `processes/*.md` | a verb that actually runs: input, movement, output |
| (none) | `AGENTS.md`, `CONTEXT.md`, `effects/CONTEXT.md` | catalogs: route, hold no cards |
| (none) | `objects/<cluster>/_index.md` | generated index; never hand-edited |

No other types. A new kind of thing becomes an `object` in an existing or new cluster.

## Frontmatter

| Field | Values | Required |
|---|---|---|
| `type` | `object`, `process` | always |
| `cluster` | `people-data`, `widget` | objects |
| `universe` | `live`, `leftover`, `ghost` | always |
| `status` | `stub`, `stale`, `verified` | always |
| `entity` | repo-relative path of the owning file | objects |
| `description` | one line, shown in `_index.md` | always |
| `verified` | `YYYY-MM-DD` | when `status: verified` |
| `commit` | short SHA the citations were checked at | when `status: verified` |
| `consumes`, `produces` | lists of relative links to object cards | processes |

A `stub` has frontmatter only. `verified` without a date, a commit and `path:line` citations is invalid; downgrade to `stale` instead.

## Naming

kebab-case file names (`person-photo.md`), machine-facing. Clusters are kebab-case folders. The card's first heading is the product name, with the code name in its first sentence when they differ. Citations are repo-root-relative `path:line` in backticks; `See` links are real relative links to the source file.

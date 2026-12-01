# Empty widget setup, December 2026

Mockups only, no app code yet. Open [index.html](index.html) in a browser; it has no external files.

## Problem

Issue #127. When the library has people but nobody has "Widget" on, the empty widget still says "Add someone" and opens a blank new-person editor, so people create duplicates instead of choosing someone they already have. With 20 people the same tap does nothing, because the app keeps at most 20.

## Variants

- **A · "On widget" sheet** (recommended): with people in the library, the empty widget asks who to show, and the tap opens a sheet that lists everyone with a switch each, in mosaic order, up to six on. The same sheet is reachable from Settings. An empty library keeps today's path to a new person.
- **B · A note that points to the switch**: the tap opens the app with three steps to the "Widget" switch in each person's edit mode. Less code, but duplicates stay possible.

## Decided

- 1 December 2026: metrics are part of the same PR (see section 4 of the page); the Lock Screen gets no instructions.
- The six-person limit belongs to the widget. Whether the 20-person library limit should go is a separate question (section 5).

## Status

Danis approved variant A on 2 December 2026; it is implemented in the same PR (#176).

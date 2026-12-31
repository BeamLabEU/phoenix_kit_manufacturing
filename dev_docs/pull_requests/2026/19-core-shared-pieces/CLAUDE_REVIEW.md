# PR #19 Review — Use core's shared pieces: migration reader and components

- **PR:** [#19](https://github.com/BeamLabEU/phoenix_kit_manufacturing/pull/19) (includes the closed #18)
- **Author:** mdon
- **State:** OPEN at review; merged into `main` with the fixes below in the commit after the merge
- **Reviewer:** Claude (Opus 5.6)
- **Date:** 2026-12-31
- **Skills applied first:** `elixir:phoenix-thinking`, `elixir:ecto-thinking`

## Scope

Moves the migration version reader to `PhoenixKit.Migrations.ModuleChain` and
replaces hand-built UI (sort headers, column modal shell, search box, stat tiles,
empty row, byte/icon/blank helpers) with core's components. The PR waited for a
core release; 3.15.0 carries all three pieces it names (`ModuleChain`, string
`field` on `sort_header_cell`, `stat_card variant="plain"`).

## Verified

- **Version reader.** Same marker format and the same answer for every marker
  form. The two changes are intended: it reads `pg_catalog` instead of
  `information_schema`, and an unreadable catalog raises instead of reading `0`.
  Core's update and status tasks report a raising coordinator and write no migration.
- **Events.** `toggle_sort` still sends `by`; `search` still sends `search`; the
  modal's `hide_column_modal` accepts the hook's params.
- **Helpers.** `Format.file_icon/1` and `Values.blank_to_nil/1` match the removed
  copies clause for clause. `Format.bytes/2` differs for negatives ("—"), and
  999,950 to 999,999 bytes now step up to "1.0 MB".

## Findings

### BUG - HIGH — the core floor admitted cores this code does not compile against (fixed)

The requirement was still `>= 3.14.1`. That core has no `ModuleChain` and no
`plain` stat card. Raised to `>= 3.15.0 and < 4.0.0`, with both pin tests,
`mix.exs` comments and `AGENTS.md`.

### IMPROVEMENT - MEDIUM — the column modal's close guard never fired (fixed)

The PR lists the close guard as a gain, but the guard listens for typed input in
the dialog's form. This draft changes through buttons and drag, so Esc or a
backdrop click still dropped it silently. The modal now passes `unsaved` when the
draft differs from the saved columns or filters (filter order does not count).

### IMPROVEMENT - MEDIUM — Apply / Defaults / Cancel scrolled away with the columns (fixed)

The buttons were inside the body, which core's modal scrolls. They are now in the
`:actions` slot; Apply keeps its form through the `form` attribute.

### IMPROVEMENT - MEDIUM — the version tests never ran by default (fixed)

They were tagged `:needs_unreleased_core` and excluded. The tag and the exclusion
are gone. Added the case the change exists for: a failing query raises
`UnreadableError` and does not read as `0`.

### NITPICK — the search box lost its clear button (fixed)

`type="search"` gave browsers' native ✕; core's toolbar is a text input. Passed
`clearable`.

### NITPICK — stale Content-Security-Policy rule in `AGENTS.md` (fixed)

It asked for feature detection of `PhoenixKitWeb.CSP.nonce/1` because the floor
predated it. The floor now guarantees it.

### NITPICK — the "Production Orders" zero is no longer muted (not changed)

The placeholder tile drew its `0` faded. The plain tile has no muted colour, and
"Coming soon" is still under it.

### NITPICK — `fk_guard/7` duplicates `ModuleChain.guarded_constraint/4` (not changed)

Both emit the same guard. It is frozen V1 SQL that tests parse, so a swap gains
nothing now; a V2 should use core's helper.

## Tests added

Close guard states and the Apply button's form, the search clear button, sorting
through the column headers (`aria-sort`), the dashboard tiles' links, and the
unreadable catalog.

## Merged work against core 3.15.0

The rest of the module (PRs #1 to #17) compiles without warnings on 3.15.0 and
its tests pass. One leftover from the last dependency refresh (`7eb40e4`, a direct
commit) is fixed: `mix.lock` kept `comeonin`, which nothing requires any more, so
`mix precommit` failed on its unused-dependency check.

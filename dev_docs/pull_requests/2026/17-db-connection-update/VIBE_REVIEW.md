# PR #17 Review — Update db_connection to 2.10.3 (security advisory EEF-CVE-2026-133555)

- **PR:** [#17](https://github.com/BeamLabEU/phoenix_kit_manufacturing/pull/17)
- **Author:** timujinne (Tymofii Shapovalov)
- **State:** MERGED (2026-12-01, merge `4683aa0`)
- **Reviewer:** Mistral Vibe
- **Date:** 2026-12-01

## Scope

PR #17 itself plus the other recent direct-to-main changes since the last
reviewed PR (#16): `292c4c9` and `5576779`/`e60e76f` (dependency updates),
`412054e` (core floor raised to 3.5.0, feature detection dropped),
`e95eb19` (CSP inline-tag lint test + AGENTS.md rule).

## Findings

### PR #17 (lockfile only)

- **No bug.** The PR changes exactly one `mix.lock` entry (`db_connection`
  2.10.3); `e60e76f` had already applied the identical update on `main`, so
  the merge is a no-op against the first parent except for the review doc.
  The locked version satisfies every requirement in `mix.exs`
  (`mix deps.get` leaves `mix.lock` unchanged) and `mix hex.audit` reports no
  retired packages or advisories — the EEF-CVE-2026-133555 bump is in.

### Recent direct commits

- **DOC DRIFT — MEDIUM (fixed):** `AGENTS.md` still claimed activity logging
  is "guarded by `Code.ensure_loaded?(PhoenixKit.Activity)`", but `412054e`
  removed that guard once the floor moved to 3.5.0 (which guarantees the
  module). The `rescue` backstop in `maybe_log_activity/5` remains, and core's
  own `PhoenixKit.Activity.log/1` rescues/catches internally (verified in
  `deps/phoenix_kit`), so the safety property is intact — only the doc was
  stale. AGENTS.md now describes the direct call plus the rescues.
- **GAP CLOSED — MEDIUM (improved):** the CSP rule added in `e95eb19`
  documented "Inline `style=\"…\"` attributes are not covered yet." `lib/` has
  no inline style attribute today, so `test/csp_inline_tags_test.exs` now scans
  markup for `style=` attributes (static and `style={…}` — both render an
  inline style attribute, which `style-src` without `'unsafe-inline'` blocks)
  and AGENTS.md says the test covers them. Sensitivity probed: a temporary
  `lib/__csp_probe.heex` with `style=\"color:red\"` fails the new test; the
  existing tag/handler tests likewise catch a probe with `<style>` and
  `onclick=` (both probes removed afterwards).
- **VERIFIED — no issue:** the `412054e` floor bump is coherent end to end —
  `mix.exs` pin `>= 3.5.0 and < 4.0.0`, locked core 3.10.0 satisfies it,
  `core_pin_conformance_test.exs` admits 3.5.x–3.9.x and rejects 1.x/2.x/3.4.x/4.0.0,
  `dependency_floors_test.exs` matches, and the dropped `ModuleChainCheck`
  exclusions in `test_helper.exs`/integration tests are safe because core 3.5.0
  ships `PhoenixKit.TestSupport.ModuleChainCheck` (checked the published 3.5.0
  tarball). The AGENTS.md CSP note that `PhoenixKitWeb.CSP.nonce/1` is newer
  than the floor is also correct: the published 3.5.0 package has no
  `PhoenixKitWeb.CSP` (it appears later, e.g. 3.10.0), so the feature-detect
  advice stays.
- **DOC GAP — LOW (fixed):** post-0.5.0 changes (floor bump, CSP test, dep
  updates incl. the db_connection advisory) had no CHANGELOG entry because
  0.5.0 was already published. Added an `## Unreleased` section recording them;
  no version bump (release cadence is the maintainer's).

## Fixes applied

- `AGENTS.md` — activity-logging bullet rewritten (direct core call at the
  3.5.0 floor, rescues intact); CSP bullet now states inline `style`
  attributes are covered by the test.
- `test/csp_inline_tags_test.exs` — new "no markup in lib/ carries an inline
  style attribute" test plus a pattern self-check (9 tests total, up from 7).
- `CHANGELOG.md` — `## Unreleased` entry for the post-0.5.0 changes.

## Verification

- `mix precommit` — clean (compile `--warnings-as-errors`,
  `deps.unlock --check-unused`, `mix hex.audit`: no advisories,
  `format --check-formatted`, `credo --strict`, dialyzer).
- `mix test` — 382 tests, 0 failures (PostgreSQL integration enabled).

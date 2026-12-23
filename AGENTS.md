# AGENTS.md

Guidance for AI agents (and humans) working in `phoenix_kit_manufacturing`.

## Project Overview

`phoenix_kit_manufacturing` is a **PhoenixKit module** — an independent Hex
package that implements the `PhoenixKit.Module` behaviour and is
auto-discovered by a host Phoenix app at startup. It has no endpoint,
router, or Ecto repo of its own; it borrows the host's via `phoenix_kit`.

Current scope (v0.2): a **Machines reference book** — machines with full
CRUD, activity logging, and many-to-many links to machine types and
operations. Machine types, operations, and defect reasons are
`phoenix_kit_entities`-backed directories (migration V5), not module-owned
CRUD — see `PhoenixKitManufacturing.EntitiesRegistry` and
`dev_docs/ENTITIES_MIGRATION_SPEC.md`. Production orders, warehouse
integration, and dashboard widgets are planned — see
`dev_docs/DEVELOPMENT_PLAN.md`.

## Common Commands

```bash
mix deps.get                # Install dependencies
mix compile                 # Compile
mix test                    # Run tests (integration auto-excluded without a DB)
mix test.setup              # createdb for the test repo (needs PostgreSQL)
mix format                  # Format code (imports Phoenix LiveView rules)
mix credo --strict          # Lint / code quality
mix dialyzer                # Static type checking
mix quality                 # format + credo --strict + dialyzer
mix quality.ci              # format --check-formatted + credo --strict + dialyzer
mix precommit               # compile (warnings-as-errors) + deps.unlock check + hex.audit + quality.ci
```

## Local cross-repo development

`phoenix_kit` resolves from Hex by default. To build/test against a **local
checkout** of core (e.g. an unpublished change), export `PHOENIX_KIT_PATH`
and Mix swaps the Hex pin for a `path:` + `override: true` dep at resolve
time. `phoenix_kit_locations` likewise needs `PHOENIX_KIT_LOCATIONS_PATH`
when the published Hex version doesn't yet include the `PlacePicker` /
`Spaces.full_path` additions used by this module:

```bash
PHOENIX_KIT_PATH=../phoenix_kit PHOENIX_KIT_LOCATIONS_PATH=../phoenix_kit_locations mix test
```

Unset ⇒ the published pin, so `mix hex.publish` and CI resolve exactly as
before. Implemented via `pk_dep/3` in `mix.exs` — never hand-edit a
`phoenix_kit` dep into a `path:` tuple; set the env var instead.

## Architecture

### How it works

1. The host app adds this package as a dependency.
2. PhoenixKit scans `.beam` files at startup and auto-discovers the module
   (zero config) via the persisted `@phoenix_kit_module` attribute set by
   `use PhoenixKit.Module`.
3. `admin_tabs/0` registers the admin pages; PhoenixKit generates routes at
   compile time from each tab's `live_view:` field.
4. Enable state is the `manufacturing_enabled` boolean setting
   (`PhoenixKit.Settings`); permissions come from `permission_metadata/0`.
5. This module's own `PhoenixKitManufacturing.Migrations` chain owns
   `phoenix_kit_machines`, `phoenix_kit_machine_type_assignments`, and
   `phoenix_kit_machine_operations`: core 3.x no longer creates them, so the
   chain builds them on a fresh install, adopts them on an install core 2.x
   built, and stamps a `pkm_schema:<N>` marker on `phoenix_kit_machines` —
   see "Database & migrations" below.

### File layout

```
lib/phoenix_kit_manufacturing.ex              # PhoenixKit.Module implementation + admin_tabs
lib/phoenix_kit_manufacturing/
  machines.ex                                 # Context: CRUD, type sync, activity logging
  entities_registry.ex                        # ETS+PubSub cache over phoenix_kit_entities
  errors.ex                                   # error atom -> gettext message
  gettext.ex                                  # module Gettext backend (en/et/ru catalogs)
  paths.ex                                    # centralized path helpers
  schemas/{machine,machine_type_assignment,machine_operation}.ex
  web/{dashboard,machines,machine_form,machine_type_template}_live.ex
```

### Key conventions

- **Module key** is `"manufacturing"` — consistent across `module_key/0`,
  `permission_metadata/0`, activity-log `module:`, and the settings key.
- **UUIDv7 primary keys**: `@primary_key {:uuid, UUIDv7, autogenerate: true}`.
- **Repo access** is `PhoenixKit.RepoHelper.repo()` (wrapped in `defp repo`);
  never hardcode a repo.
- **Paths**: always via `PhoenixKitManufacturing.Paths` (which routes through
  `PhoenixKit.Utils.Routes.path/1`) — never hardcode `/admin/manufacturing`.
- **URL paths** use hyphens/slashes, never underscores; tab IDs are atoms.
- **`enabled?/0`** rescues *and* `catch :exit`s, returning `false` — the DB
  may be unavailable.
- **Activity logging** is fire-and-forget: `PhoenixKit.Activity.log/1` is
  called directly (the 3.13.0 core floor guarantees the module — no
  `Code.ensure_loaded?` guard), and both core's `log/1` and this module's
  `maybe_log_activity/5` rescue internally, so a host that hasn't run core's
  activity migration never crashes. Changeset-error metadata records field
  *names* only (no PII).
- **LiveViews** wrap context reads in `rescue` and carry a defensive
  `handle_info/2` catch-all logging at `:debug`, so a not-yet-migrated host
  degrades instead of 500-ing.
- **Machine** identifiers (name/code/…) use plain core inputs; `Machine` is
  the only reference-book schema still module-owned.
- **`machine_type`/`operation`/`defect_reason`** live in
  `phoenix_kit_entities` (migration V5, see
  `dev_docs/ENTITIES_MIGRATION_SPEC.md`) — not module-owned CRUD. Reads and
  form pickers go through `PhoenixKitManufacturing.EntitiesRegistry` (ETS
  cache, invalidated via `PhoenixKitEntities.Events` PubSub); editing is the
  generic entities admin UI (`/admin/entities/:slug/data`, e.g.
  `/admin/entities/machine_type/data`), not a module-owned form. One
  exception: `machine_type`'s `field_template` (rendered as dynamic
  `metadata` inputs on the machine form) lives in
  `metadata["field_template"]`, a column the generic entities form never
  edits — `Web.MachineTypeTemplateLive` is a small hidden-route
  (`visible: false`) mini-editor just for that field, reachable from a
  pencil icon next to each type badge on the machine form.

### Database & migrations

The 3 runtime tables (`phoenix_kit_machines`,
`phoenix_kit_machine_type_assignments`, `phoenix_kit_machine_operations`)
belong to this module's own versioned chain,
`PhoenixKitManufacturing.Migrations` (`migration_module/0`), which
`mix phoenix_kit.update` discovers and drives the same way it drives core's
own chain. Core 2.x built them in its `V144` (parent
[phoenix_kit](https://github.com/BeamLabEU/phoenix_kit) project); since core
3.0, which this module's `>= 3.13.0` floor requires, `V144` only moves core's
version marker and core never touches a module's table
(`PhoenixKit.Migrations.ModuleOwnedTables`). So V1 does two jobs: on a fresh
install it **creates** all 3 tables in full, and on an install core 2.x
built it is a pure **adoption** (Phase 0) that changes nothing except
stamping a `pkm_schema:1` marker (a `COMMENT ON TABLE`) on the anchor table,
`phoenix_kit_machines` — every `CREATE TABLE`/pkey/index/FK statement is
`IF NOT EXISTS`/DO-guarded, so there it is a no-op.
`down/1` never drops any of the 3 tables, for any target — see
`PhoenixKitManufacturing.Migrations`' moduledoc for the full ownership
writeup, including why `machine_type_uuid`/`operation_uuid` deliberately
get no FK (soft references into the separate `phoenix_kit_entities`
package).

Phase 1 (a future shape change) needs a core-side `ExpectedSchema` manifest
update first, or `mix phoenix_kit.repair` silently reverts it, plus a
regenerated module manifest (`PhoenixKitManufacturing.ExpectedSchema`, see
its header). Phase 2 (core no longer creating these tables) has happened
with core 3.0: V1 alone builds the complete 22-column `phoenix_kit_machines`
shape (plus the 2 join tables) from nothing.

For the full column/index list and the upgrade-path note for hosts running
the previously-published `0.2.0` (module-owned schema V1), see V144's
moduledoc (`lib/phoenix_kit/migrations/postgres/v144.ex` in core); for
hosts with real rows still sitting in the pre-V144
`phoenix_kit_machine_types`/`phoenix_kit_operations`/
`phoenix_kit_defect_reasons` directory tables, see
`dev_docs/LEGACY_DATA_MIGRATION.md` in this repo.

The `machine_type`/`operation`/`defect_reason` directories the module reads
through `EntitiesRegistry` are **not** migration DDL either: the three
blueprint entities backing them are provisioned by
`PhoenixKitManufacturing.EntitiesRegistry.init/1` at boot — an idempotent
get-or-create against `phoenix_kit_entities`, retried at the top of every
reload until all three are confirmed present (see that module's own
moduledoc for the mechanics).

The test suite builds its schema in `test/test_helper.exs`: core's
versioned migrations via `PhoenixKit.Migration.ensure_current/2`, then the
chains of the sibling modules it depends on (comments, entities, locations),
then this module's own `PhoenixKitManufacturing.Migrations.up_statements/2`,
which creates the 3 machine tables. The plain Hex pins are sufficient:

```bash
mix test
```

To test against unpublished local checkouts instead, use the env-var
swap from "Local cross-repo development" above:

```bash
PHOENIX_KIT_PATH=../phoenix_kit PHOENIX_KIT_LOCATIONS_PATH=../phoenix_kit_locations mix test
```

## Testing

Two-level suite (see `test/test_helper.exs`):

- **Unit** tests (schemas, changesets, `Paths`, behaviour compliance) always
  run — no DB needed.
- **Integration** tests are tagged `:integration` (via `DataCase` /
  `LiveCase`) and auto-excluded when PostgreSQL is unavailable. The helper
  applies core migrations via `PhoenixKit.Migration.ensure_current/2` and
  the sibling modules' chains, then applies
  `PhoenixKitManufacturing.Migrations.up_statements/2` directly — which
  creates the 3 machine tables and stamps the `pkm_schema:1` marker (see
  "Database & migrations" above) — then uses `Ecto.Adapters.SQL.Sandbox`.

Test connections accept `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, and
`PGDATABASE`. A blank `PGDATABASE` uses `phoenix_kit_manufacturing_test`;
`MIX_TEST_PARTITION` is appended to either the default or overridden database
name. `PGPOOL` must be a positive integer when set (an empty value uses the
default pool size). For example:

```bash
PGDATABASE=manufacturing_test PGPORT=5544 PGPOOL=4 mix test
```

Version-compliance: `test/phoenix_kit_manufacturing_test.exs` asserts
`version/0` equals the current release. Keep it in sync (see below).

## Content-Security-Policy

The module works under a host policy that allows inline code by nonce only
(`script-src 'self' 'nonce-…'`); core's guide is
`guides/content-security-policy.md`. It renders no inline `<script>` /
`<style>` and no inline event handler today: the one `<script>` in `lib/`
(`files_card.ex`) is a colocated hook, which the compiler extracts into the
host's JS and never renders.

- No inline event handlers (`onclick=`, `onerror=` …): no nonce covers an
  attribute. Use a `phx-` binding or a (colocated) hook.
- A new inline `<style>` / `<script>` carries the page's nonce. Core's
  `PhoenixKitWeb.CSP.nonce/1` is newer than this module's core floor, so read
  it through a feature-detecting helper (`Code.ensure_loaded?/1` +
  `function_exported?/3` + `apply/3`, answering `nil` on an older core;
  reference: `PhoenixKitComments.Web.CSP`). Never raise the core floor for it.
- `test/csp_inline_tags_test.exs` enforces it, including inline `style`
  attributes (`style="…"` and `style={…}`), which `style-src` without
  `'unsafe-inline'` blocks like an inline tag.

## Versioning & Releases

Bump the version in **three places**:

1. `mix.exs` — `@version`
2. `lib/phoenix_kit_manufacturing.ex` — `version/0` (reads `@version` from
   `mix.exs`, so this is automatic)
3. `test/phoenix_kit_manufacturing_test.exs` — the `version/0` assertion

Tags are **bare version numbers** (no `v` prefix): `git tag 0.2.0 && git push
origin 0.2.0`. Add a `CHANGELOG.md` entry (`## X.Y.Z - YYYY-MM-DD`, newest
first) and run `mix precommit` clean before tagging. Publish to Hex *before*
tagging.

## Commit & PR conventions

- Commit messages start with an action verb: `Add`, `Update`, `Fix`,
  `Remove`, `Merge`.
- **Review files** (same rule as `phoenix_kit` core). Where a review goes depends on what was reviewed:

  | What was reviewed | Where the review goes |
  |---|---|
  | One pull request | `dev_docs/pull_requests/{year}/{pr_number}-{slug}/{AGENT}_REVIEW.md` |
  | A release (everything since the last release, before the next) | `dev_docs/release_reviews/{version}/{AGENT}_REVIEW.md` |
  | Anything else (direct commits, a batch of merges, a topic, a week) | `dev_docs/reviews/{YYYY-MM-DD}-{topic}/{AGENT}_REVIEW.md` |

- ⚠️ **`dev_docs/pull_requests/` holds pull requests only.** Every folder in it starts with a real PR number. A review of anything that is not one PR goes to `release_reviews/` or `reviews/`. A review of several PRs at once writes one file per PR there and its summary in `reviews/`.
- **Only `pull_requests/` has a `{year}/` level.** `release_reviews/` is by version (`1.2.0`, no `v`), `reviews/` by the day of the review and a topic (`2026-11-05-direct-commits`).
- **A release review is filed under the version it is for**, not under a date. The folder is made when the first review is written, and is used by every agent reviewing that release.
- **Each agent writes its own file** (`CLAUDE_REVIEW.md`, `CODEX_REVIEW.md`, `GEMINI_REVIEW.md`, …) and never edits another agent's. A second review of the same thing by the same agent is a new section in its own file, or a file with the date in its name (`CODEX_REVIEW_2026-11-21.md`). `FOLLOW_UP.md` beside the reviews records how each finding was resolved.
- **A review is written to its file, not only said in the chat.** A review that fixed things names the commits.
- **Severities:** `BUG - CRITICAL/HIGH/MEDIUM`, `IMPROVEMENT - HIGH/MEDIUM`, `NITPICK`.

---
name: deskilo-supabase-migration
description: Writing, numbering and proving a DesKilo Supabase migration, RPC, policy or pgTAP file — the number claimed only in the atomic READY push (refs/mig/N with refs/ready, lowest free N), the file shape (SPDX, risk line, system columns, revokes, version marker), sql_check.sh, the lane db-preview with files=true whose contract, policies and function snapshots are copied byte-exact, the instance bundle, the SQL-side registries (event types, permission catalog, feature registry), anchored patches with pg_temp.anchor_replace. Trigger whenever a change adds or edits anything under supabase/migrations or supabase/tests/database, or changes an RPC, policy, trigger or table.
---
# Supabase migrations in DesKilo

Binding rules: AGENT_RULES "Every migration ends with its version", "System
columns on every table", "A grant row never proves access", and the pgTAP traps
under "Testing rules".

**Essentials**
1. The number is claimed only at READY: one `git push --atomic` of `refs/mig/N`, `refs/migby/N/<branch>` and
   `refs/ready/<branch>`, N the lowest free number (§1).
2. No SQL on the hosted dev project, ever. While writing, run `python3 ~/.claude/lane-tools/db.py 961 341` (your pgTAP
   numbers): a database of this machine answers in seconds (§3).
3. It writes `contract.txt`, `policies.txt` and the function snapshots into the worktree: commit them, never edit them (§4).
4. Set `requiredSchemaVersion` to the newest migration of the branch; the build makes `bundle.json`, the repository keeps
   only a placeholder. `after_merge.sh` applies merged migrations; an agent never applies one.

Idioms and incidents: [reference.md](reference.md).

**Effect on apps (ADR 0053, #3728).** Before the file is final: a function keeps its
meaning for a caller that does not send a new parameter (default reproduces the old
behaviour; a changed signature is a new function); no second meaning for a column or a
status; an object the app writes whole is merged, never replaced; remove or narrow
nothing until the installation's floor allows it (it does not exist yet: remove
nothing). From the next migration the line after `-- risk:` is
`-- apps: additive | needs app at least N | breaks apps below N`, required from 0898 by
`test/lint/consumer_contract_test.dart` (an `additive` file drops and renames nothing and changes no function's parameters without defaults; the drop-and-recreate below is judged by the new list; `breaks apps below N` raises `deskilo_app_floor()` to N in the same file). The
database job proves every released app's calls and columns are still served
(`scripts/consumer_contract_check.sh`), and that each name a released app reads out of an answer still
stands in the function. A name that moved, a value of another kind or one that became empty is found only for
the functions noted in `contracts/consumer/answers/`: when a migration changes the answer of one of them, run its
`*_answers_*.sql` file and `test/lint/consumer_answer_kinds_test.dart`; after a meant change take the notes again
(`tool/consumer_answers.dart`, its header says how) and give each difference from a release its line with
`difference` and a reason in `answers_meant.json` (ADR 0053, section 4). Say in the READY note, in one sentence, what an app of the
last release does after the change. Rules: AGENT_RULES, "Every migration ends with its version".

## 1. The number
- Files are `supabase/migrations/NNNN_name.sql`; pgTAP files `supabase/tests/database/NN_name.sql`.
- Work under a provisional number. At READY, N is the lowest free number: above the int tip's latest migration and
  every `refs/mig/*` on origin. Re-check the int tip immediately before the push, rename the file, its
  `set_deskilo_schema_version(N)` and `requiredSchemaVersion` (`lib/core/instance/schema_compatibility.dart`),
  then push `refs/mig/N`, `refs/migby/N/<branch>` and `refs/ready/<branch>` in ONE
  `git push --atomic` with create-only leases. Never a `refs/mig` in a wip push; never force.

## 2. The file
- Line 1 `-- SPDX-License-Identifier: AGPL-3.0-or-later`; line 2
  `-- risk: additive|transforming|destructive` (a destructive one names the backup).
- Every `create table` is followed by `select public.ensure_system_columns('<table>');`
  (lint `system_columns_test`) and, from 1018 on, by
  `select public.ensure_table_guards('public.<table>', <read permissions>, <write permissions>);`
  (1017, lint `table_guards_test`): RLS, the `<table>_select` read policy (members, or the
  permissions named), `<table>_insert`/`_update`/`_delete` (one per verb, never `for all`, so writing never grants a read) only where write permissions are named, the restrictive
  `mcp_delegated_deny`, and `personal_native_session` for a table without `workspace_id`.
  Never write those policies by hand. Each policy still gets its line in
  `assets/instance/policies.txt` (pgTAP 61/79 and `policy_manifest_test`), and a decision in the export-coverage lints
  (`workspace_export_coverage_test`, `gdpr_export_coverage_test`).
- `revoke execute … from public, anon` in the SAME file that first creates a
  function: `CREATE OR REPLACE` keeps the existing ACL, so a later file cannot fix it.
- Adding a defaulted parameter: `drop function if exists public.f(<old signature>);`
  first, or calls become ambiguous between two overloads.
- A long function you do not own is patched at an asserted anchor with
  `pg_temp.anchor_replace(def, old, new)` (0227/0230; returns NULL on a miss —
  raise then). The pgTAP file must EXECUTE every branch the patch touches (reference.md).
- An applied file is never rewritten: a later fix is a new migration.
- A statement that writes rows of a business stands between `select public.rest_lets_migration();` and
  `select public.rest_lets_nobody();` (`perform` in a do block), or carries `-- rest: <reason>` (1560, lint `migration_rest_test`).
- A file that changes a master's shape and carries its rows has a kept upgrade fixture: a pgTAP file with
  the old shape's rows (a word typed twice, a blank, a value no record matches), the file's own upgrade text
  between `-- BEGIN UPGRADE <file>` / `-- END UPGRADE`, and nothing-lost assertions (#4540, lint
  `master_upgrade_fixtures_test`; 634, 635, 641 and 642 are the pattern).
- LAST statement: `select public.set_deskilo_schema_version(NNNN);` (lint
  `migration_version_marker_test`).

## 3. Prove — on this machine's database, never on dev
1. `python3 ~/.claude/lane-tools/db.py 961 341` in the worktree, committed or not: the replay, the policies, the contract,
   the function snapshots and these pgTAP files, in 10 to 40 seconds. Without numbers: the whole suite.
2. Red first: the new pgTAP file fails without the migration; with it, the run is green.
3. Done and committed: `~/.claude/lane-tools/check.sh`, which runs the whole suite beside the other checks. `CHECK GREEN
   <sha>` with `database green here` is the evidence for READY; no database preview is needed.
4. Only CI has two sessions. A race script needs `gh workflow run db-preview.yml --ref <lane db branch> -f race=<script>`,
   and so does an item for which the check says `NO DATABASE VERDICT` (`-f files=true`, files copied byte-exact).

## 4. Contract digest and generated files
- `quality · database` fails on a stale `assets/instance/contract.txt`, `assets/instance/policies.txt` or a function
  snapshot (`supabase/schema/functions/`). `db.py` writes all three from the replay; commit them with the migration.
  The replay's text, never the hosted project's.
- **Share line**: a whole restatement longer than 80 lines carries `-- restates NNNN: K of N lines change` directly
  above it; `dart run tool/migration_share.dart` prints it, counted as `migration_review_classes_test` counts it.
- `db.py` reads a pgTAP file as `pg_prove` does: it counts the plan, and a top-level `select` that prints `ok` (a
  setup call returning text) is read as a test. Run setup calls in a `do` block.
- A test that compares a list sorted by name says `order by name collate "C"`: `db.py` sorts by bytes (capitals first), CI
  and the hosted server by the language, so the same list comes in another order there.
- **Function snapshot** (#4397): `supabase/schema/functions/<name>.sql` holds `pg_get_functiondef` of each public
  function a migration creates or restates; the database job fails without it. `db.py` writes them and removes the
  file of a dropped function.
- `docs/database/dictionary.json` drift only WARNS on a train (#2089);
  `CI · Dictionary refresh` regenerates it after the merge. Do not chase it.
- After a conflict on `assets/instance/bundle.json` run `dart run tool/build_instance.dart`: it writes the placeholder again.
- Lists that name every new thing, and that `rules.py` does not run; run the ones your change touches before the check:
  a table or key column: `899_what_a_moving_business_takes.sql` (travels, waits, anew or stays) and
  `workspace_export_coverage_test`; a country column: `889_country_values_audit.sql`; a route: `feature_off_table_test`,
  `desk_guard_pages_test`; a provider that lives on: `business_switch_test`; a changed privacy text: a migration that publishes it.
- Never open a new `security definer` function to `anon`: the server doctor alarms, and only the merge run shows it. Put what a
  policy asks into a column instead.
- After a change of the number alone, `python3 ~/.claude/lane-tools/number_only.py OLD_SHA NEW_SHA` says YES: then `db.py` and
  `rules.py` are enough, no second whole check.
- A migration that restates a ready-made template (`workspace_templates`, for a new function in `association_fr`) carries
  the text of `supabase/templates/<key>.json` as it is after every take-in of the int tip: the older text would undo what
  another branch repaired in it. `993_create_business.sql` finds an older floor plan; nothing finds the rest.
- An MCP catalogue change: the latest migration defining `mcp_operation_catalogue()`
  carries `renderMcpCatalogueSql` verbatim (`mcp_contract_test`).

## 5. Registries on the SQL side
- **Event types**: `events_type_check` + `validation_policies_event_type_check` both
  list every type — extend both, seed the policy row per workspace, and the client's
  FOUR places (AGENT_RULES "Validation domains").
- **Permissions**: a new `WorkspacePermission` = a migration restating
  `public.role_permission_catalog()` whole (0195 moved the array there; 0340 is the
  latest); `roles_screen_test` reads the LATEST definer of that function.
  `has_permission` admin defaults are a literal list too.
- **Features**: `public.feature_registry()` reads `feature_registry_entries` (0949); a migration carries the
  rows `build_feature_registry_sql.dart` prints between its markers (`feature_registry_sql_test`) and never restates
  the function; gates call `public.feature_effective(ws, 'key')`.
- `invoices_no_mutation` (→ `invoices_immutable()`): lift only for test data, re-arm.
  A guard comparing whole rows subtracts `public.system_column_names()`.
- Decisions apply through an AFTER UPDATE trigger on `events`, never a branch in
  `respond_to_event` (0151 idiom).
- Registries are ROWS (#4396), never a restated function: a feature is a row of `feature_registry_entries` (0949,
  `dart run tool/build_feature_registry_sql.dart`), a template field a row of `template_field_entries` (1046,
  `dart run tool/build_template_field_registry_sql.dart`), a table the export writes whole a row of `export_tables`
  (1047: append `('<table>', null)` between the `-- BEGIN/END EXPORT TABLE ROWS` markers, or the right that guards it;
  `workspace_export_coverage_test` reads every block), a table a person's own export reads whole a row of
  `personal_export_tables` (#4352: append `('<key>', '<table>', '<person column>', '<scope>')` between the
  `-- BEGIN/END PERSONAL EXPORT ROWS` markers; `gdpr_export_coverage_test`). Each lint fails on a restatement of the old function.
- A rendering that exists in SQL and Dart (`profile_full_name` / `fullName`, …) changes
  in both; `personal_info_test` pins Dart to the SQL harness output.

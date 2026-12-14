---
name: deskilo-supabase-migration
description: Writing, numbering, proving and applying a DesKilo Supabase migration, RPC, policy or pgTAP file — the number taken at push time, the file shape (SPDX, risk line, system columns, revokes, version marker), the rolled-back harness/pgTAP probe on the dev project before apply_migration, APPLIED.sha256, the predicted contract digest, the instance bundle, the SQL-side registries (event types, permission catalog, feature registry), anchored patches with pg_temp.anchor_replace. Trigger whenever a change adds or edits anything under supabase/migrations or supabase/tests/database, or changes an RPC, policy, trigger or table.
---
# Supabase migrations in DesKilo

Binding rules: AGENT_RULES "Every migration ends with its version", "System
columns on every table", "A grant row never proves access", and the pgTAP traps
under "Testing rules". The generic harness shape (one transaction, impersonation,
per-case subtransactions, results in the aborting RAISE) is the user-level
`supabase-live-rpc-testing` skill; this one is DesKilo's ritual.

**Essentials**
1. Number = master's latest + 1 **at push time**; never push into a gap; first merge keeps it.
2. Prove on the dev project first (rolled-back harness or pgTAP probe, red first), then
   `apply_migration` with the exact file text — all BEFORE the first push.
3. `dart run tool/record_applied_migrations.dart` → commit `supabase/APPLIED.sha256`; an applied file never changes again.
4. Predict `assets/instance/contract.txt` and the function snapshots in one step with `tool/migration_predict.sh`; on exit 2, and for every new pgTAP file, run the database preview on the pushed branch BEFORE the pull request opens (§4).
5. `dart run tool/build_instance.dart`; check `bundle.json` names every migration.

Idioms, pgTAP probe mechanics and incidents: [reference.md](reference.md).

**Effect on apps (ADR 0053, #3728).** Before the file is final: a function keeps its
meaning for a caller that does not send a new parameter (default reproduces the old
behaviour; a changed signature is a new function); no second meaning for a column or a
status; an object the app writes whole is merged, never replaced; remove or narrow
nothing until the installation's floor allows it (it does not exist yet: remove
nothing). From the next migration the line after `-- risk:` is
`-- apps: additive | needs app at least N | breaks apps below N`, required from 0898 by
`test/lint/consumer_contract_test.dart` (an `additive` file drops and renames nothing and changes no function's parameters without defaults; the drop-and-recreate below is judged by the new list; `breaks apps below N` raises `deskilo_app_floor()` to N in the same file). The
database job proves every released app's calls and columns are still served
(`scripts/consumer_contract_check.sh`); say in the PR text and the ready line, in one sentence, what an app of the
last release does after the change. Rules: AGENT_RULES, "Every migration ends with its version".

## 1. The number
- Dev project `zwzbynivewivvjmripeb` (never the tankstellen project). Files are
  `supabase/migrations/NNNN_name.sql`; pgTAP files `supabase/tests/database/NN_name.sql`.
- Claim the number you intend in `.agent-work/<issue>.json`
  before writing the file — a courtesy, never a reason to leave a gap. pgTAP
  files take the next free number the same way.
- At PUSH time take master's latest + 1. A gap fails the upgrade check ("pending N,
  want N+1") and costs a merge plus another full run. If another open PR holds the
  same number, push anyway: whoever merges first keeps it; the other renames inside
  the merge-master commit it needs anyway — file name, `set_deskilo_schema_version(N)`,
  `requiredSchemaVersion` (`lib/core/instance/schema_compatibility.dart`), then
  `record_applied_migrations` and `build_instance`.
- `set_deskilo_schema_version` is monotonic (`greatest`): after renumbering a file
  already applied to dev DOWN, set `public.deskilo_schema_version` directly on dev
  and say so in the handoff.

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
  raise then). The harness must EXECUTE every branch the patch touches (reference.md).
- An applied file is never rewritten: a later fix is a new migration.
- A file that changes a master's shape and carries its rows has a kept upgrade fixture: a pgTAP file with
  the old shape's rows (a word typed twice, a blank, a value no record matches), the file's own upgrade text
  between `-- BEGIN UPGRADE <file>` / `-- END UPGRADE`, and nothing-lost assertions (#4540, lint
  `master_upgrade_fixtures_test`; 634, 635, 641 and 642 are the pattern).
- LAST statement: `select public.set_deskilo_schema_version(NNNN);` (lint
  `migration_version_marker_test`).

## 3. Prove, apply, record — on dev, before the first push
1. **Red first.** Run the migration + its assertions as ONE rolled-back
   `execute_sql`: either a `do $harness$ … raise exception 'HARNESS_RESULTS %' …`
   block (impersonate with `perform set_config('request.jwt.claims',
   json_build_object('sub', uid, 'role','authenticated')::text, true)`; pick
   fixtures by name (`workspaces.name ilike 'COWORKONTI%'`), never by id; negative paths in nested
   `begin … exception when others then v_err := sqlerrm; end;`), or the pgTAP
   file itself through the probe loop (reference.md "pgTAP probe"). Before the
   migration the new behaviour's rows fail; after it, `failed=0`.
2. `apply_migration` with the SAME text (pre-authorised on the dev project). A
   migration stacked on an unmerged one: apply the earlier one to dev first, so
   the probe stays small (an app requiring N accepts a server at N+1).
3. Verify: a `select` proving columns/functions/triggers exist, and
   `md5(prosrc)` against the file's `$fn$` bodies (a chunked md5 finds WHERE they
   differ; comment drift is harmless, logic drift is not).
4. `dart run tool/record_applied_migrations.dart` → commit `supabase/APPLIED.sha256`.
   Then `scripts/migration_drift.sh <project-ref>` (#4552): does the project's migration ledger
   (`supabase_migrations.schema_migrations`) agree with the files? One line when it does; else each
   file, its first differing statement and the routines it defines. Whitespace, comments and the
   version marker never count. A difference only in a body's comments is listed apart.
   A file applied by a query (`supabase db query --file`, the post-merge apply) writes no ledger
   entry: the ledger ends where that began, and every file after it is checked against
   `supabase/APPLIED.sha256` instead. So the apply step always ends with `record_applied_migrations`.
5. After an RPC change, run the rolled-back live harness against the applied
   function too — the fake answers what the test says, the database what the text means.

## 4. Contract digest and generated files
- `quality · database` is a REQUIRED check: a stale `assets/instance/contract.txt`
  holds the PR open. Before the first push, ONE command (#4563):
  `tool/migration_predict.sh [--also name,name] [supabase/migrations/NNNN_x.sql]`. In one rolled-back
  transaction on dev it applies the branch's migrations above dev's version and writes both the contract
  lines and the function snapshots (below). It owns every routine the migrations create, drop, patch by
  anchor or change with `alter function` (volatility, security, search_path: the line and its body digest),
  and every constraint and trigger of a table they create or change, and every contract line that differs
  before and after them in that transaction (a constraint rewritten by dynamic SQL). A line read after an anchored patch
  is dev's text, which can drift from the replay: the preview's comparison stays the proof.
  Never contract_predict's raw query or function_snapshot_predict alone: `contract_predict.dart sql` reads dev as it
  stands, so a restated function gets dev's old body digest and a new one has no line (#4573).
- **Share line** (#4397 part 4, #4563): a restatement longer than 80 lines carries `-- restates NNNN: K of N lines
  change` directly above it. `tool/migration_predict.sh` ends by printing that exact line for each long restatement of the
  branch (`dart run tool/migration_share.dart` prints it alone), counted as `migration_review_classes_test` counts it:
  N the lines of the definition in the migration, K those not in the newest earlier definition. Paste it as printed,
  number included (the newest earlier migration defining the function whole, never a later anchored patch), before
  lane_ready. K counts body lines only, so it is the same whether the earlier definition is a migration of the branch
  or the snapshot at the merge base.
- **Exit 2** names what it cannot predict (the old `contract_predict.dart sql|apply`, or
  `--applied` with a patch loop naming its routines in data). Then the replay answers, BEFORE the pull request opens (#3751): push the
  branch, `gh workflow run db-preview.yml --ref <branch>` (the replay from empty, the
  policies, the contract and `supabase test db`: one job, about 8 minutes), and when
  its verdict names a file, `gh run download <run> -n database-preview` and commit its
  `contract.txt` / `policies.txt` — the replay's text, never the hosted project's.
  A full Quality run is not the way to learn a contract line: it costs 25 minutes
  and a second run.
- The preview is also the only place before the pull request where `pg_prove` reads
  a pgTAP file: it counts the plan, and a top-level `select` that prints `ok` (a
  setup call returning text) is read as a test. Run setup calls in a `do` block.
- **Function snapshot** (#4397): `supabase/schema/functions/<name>.sql` holds `pg_get_functiondef` of each public function, and
  the database job fails when a migration changes a function without its file. `tool/migration_predict.sh` writes
  them with the contract lines (as `tool/function_snapshot_predict.sh` alone does). It reads dev's schema version,
  puts every migration of the branch above it first (and names them), refuses when dev is at a number this branch lacks
  (merge the int branch), applies them on dev in ONE rolled-back transaction, writes the file of every function they create or restate,
  and removes the file of one they drop. `--also` names a function patched another way (an anchored `execute`): its dev text
  may differ from the replay, so take the job's `report/functions/<name>.sql` if the diff says so. Commit the changed files.
  It also finds what a migration patches by anchor (`pg_get_functiondef('public.<name>…`) or changes with `alter function`.
- **A long restatement states its share** (#4397 part 4, from 1048): a whole restatement whose new body is longer than 80
  lines carries `-- restates NNNN: K of N lines change` above it -- K the lines that differ from the newest earlier
  definition (an earlier migration of the branch that restates it, else the snapshot at the merge base with
  origin/master), N the lines of the new body. The predict prints the line; migration_review_classes_test checks it.
- `docs/database/dictionary.json` drift only WARNS on a PR (#2089);
  `CI · Dictionary refresh` regenerates it after the merge. Do not chase it.
- After merging master into a migration branch, run `dart run tool/build_instance.dart`
  yourself (preflight did not) and check `bundle.json` names every migration.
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

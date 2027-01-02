# CI and automation

This page explains what DesKilo's GitHub Actions workflows run, how their results inform merge readiness, what they publish, and how to diagnose a failure. Start with the [Actions dashboard](https://github.com/fdittgen-png/deskilo/actions) for a particular run.

**Historical baseline: 31 October 2026**, against [master at `5db10f44bf`](https://github.com/fdittgen-png/deskilo/tree/5db10f44bf6e1c0550a2c56ccdfa2a88c906bba8/.github/workflows) and the then-live `master` branch-protection API. The linked source files are the authority when the implementation changes. Cron times below are **UTC**, so their local time changes with daylight saving.

**Scoped recheck on 6 November 2026:** the [branch API](https://api.github.com/repos/fdittgen-png/deskilo/branches/master) returned `protected: false`, with protection-summary `enforcement_level: off` and an empty required-context list. The [quality workflow at `ab9d42c3c4`](https://github.com/fdittgen-png/deskilo/blob/ab9d42c3c4c3dd821e52a5343685071c3ecd0222/.github/workflows/quality.yml) defines six test shards. The merge-enforcement and shard descriptions below reflect this recheck; the remaining inventory retains its historical baseline.

## Contents

- [The merge gates](#the-merge-gates)
- [Quality workflow and test shards](#quality-workflow-and-test-shards)
- [Database verification](#database-verification)
- [Other validation workflows](#other-validation-workflows)
- [Previews of a branch](#previews-of-a-branch)
- [Efficiency of the checks](#efficiency-of-the-checks)
- [Scheduled health and maintenance](#scheduled-health-and-maintenance)
- [Release and publishing workflows](#release-and-publishing-workflows)
- [Artifacts and evidence](#artifacts-and-evidence)
- [Diagnosing and retrying a failed run](#diagnosing-and-retrying-a-failed-run)
- [Local preparation and maintenance](#local-preparation-and-maintenance)

## The merge gates

GitHub displays **workflow names** in the Actions sidebar and **job names** as status checks. These are different identifiers. The workflow group describes its purpose:

| Prefix | Purpose |
| --- | --- |
| `CI` | Pull-request validation or maintenance supporting it |
| `Nightly` | Scheduled regression evidence outside the pull-request path |
| `Release` | Builds and delivery to app stores or desktop users |
| `Publish` | Web, hosting packages, listing material, functions, or release assets |
| `Status` | Operational inspection; some workflows also offer explicit write options |
| `Tools` | Manually dispatched utilities |

**Project policy requires all three contexts below to finish successfully for the exact candidate before any merge.** The observed branch settings above do not establish GitHub enforcement of that policy; the person or agent merging must still satisfy it.

| Workflow result | What must succeed for that result to pass |
| --- | --- |
| `analyze · l10n gate · test · coverage` | Preconditions, all six test shards, complete and consistent test evidence, and coverage floors |
| `quality · database` | The database disciplines, or an independently recorded classifier verdict that they do not apply |
| `quality · report` | The complete quality table, its inputs, and all required upstream jobs |

**The checks count only when they ran with the newest `master` in the branch** (since 1 January 2027). Two pull requests can each be green and break `master` together. The committed rules ask GitHub for it (`strict_required_status_checks_policy`), and every session checks it by itself right before it merges, because an administrator's account may pass over the rule: [the exact step](https://github.com/fdittgen-png/deskilo/blob/master/docs/AGENT_RULES.md#decide-commit-never-park-owner-2026-10-25). Source-controlled workflow logic alone cannot force that wait. Readiness also requires the correct migration sequence and regenerated outputs when the target changes.

A green code aggregate includes the shard verdicts. Additional native and format checks remain useful evidence. If platform protection is configured to require these results, changes to their names must be coordinated with those settings.

[Protection verification script](https://github.com/fdittgen-png/deskilo/blob/master/scripts/branch_protection.sh) distinguishes `verified-match`, `verified-drift`, and `unverified-access`. It compares the [committed rules](https://github.com/fdittgen-png/deskilo/blob/master/docs/ci/master-ruleset.json) with the ones GitHub enforces on `master`. The daily instance doctor runs it and ends red on any difference; only `verified-match` proves enforcement.

## Quality workflow and test shards

[`quality.yml`](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/quality.yml), **CI · Quality report**, runs on every pull request, every push to `master`, manual dispatch, and daily at **04:30 UTC**. Draft pull requests run validation too. Flutter is pinned to **3.47.5** in this source snapshot.

```mermaid
flowchart TD
    E["PR, master push, schedule or dispatch"] --> C["Classify change"]
    E --> G["Gate and core shards"]
    E --> M["Two money shards"]
    E --> F["Workspace and other feature shards"]
    C --> D["Four database jobs or evidenced stand-down"]
    G --> A["Code aggregate and coverage"]
    M --> A
    F --> A
    C --> Q["Final quality report"]
    A --> Q
    D --> Q
```

Each shard box groups independent jobs; the table below names all eight. They run independently on Ubuntu runners. The database jobs start after classification and run beside them. The final report waits for classification, every shard, the code aggregate, and database verification.

### Change classification

[The shared classifier](https://github.com/fdittgen-png/deskilo/blob/master/tool/ci_classify/classify.dart) selects expensive **database**, **topology** and **browser** work. It reads the complete pull-request diff from full Git history, uses NUL-delimited paths, and counts both names of a renamed file.

- A known independent change can mark the database, topology or web discipline `not_applicable`, with a reason and classifier version in an artifact.
- SQL, backend contracts and the programs the SQL jobs start select **database**: the disciplines, the races and the lifecycle. The physical topology also runs the app's own code, so the production sources its tests import select **topology** alone. Both lists are read from the workflow, the scripts and the import graph on every run, not kept by hand.
- Fixtures and baselines under `test/` select neither: no database job opens one, and a test holds that. A Dart file under `tool/` selects a job only when that job starts it or imports it.
- A file's extension alone is insufficient to establish independence.
- Browser inputs include `lib/`, `web/`, `assets/`, path-dependent `packages/`, and dependency manifests.
- Workflows, scripts, generators, dependency changes, an unknown base, an incomplete or empty diff, or a failed classifier select full validation. Pushes, schedules, and dispatches also select everything, except a merge run (a dispatch on `train/*` or `check/*`): its scope comes from the same classifier and from the import graph, and a change that can reach every test but not the database runs every shard without the database jobs.
- Code analysis and the Flutter suite still run for documentation changes. Documentation participates in generated help and parity checks.

Standing down is a recorded result, not silently skipping a required job. Missing or malformed classification evidence fails closed.

### What each shard runs

The assignment comes from [`tool/quality_rows/shard_of.dart`](https://github.com/fdittgen-png/deskilo/blob/master/tool/quality_rows/shard_of.dart), not a manually duplicated list of files in YAML.

| Shard ID | Job name | Selection | Job timeout |
| --- | --- | --- | --- |
| `secrets` (not a test shard) | `quality · secret scan` | The files and, on a pull request, every commit of its range, read by the pinned scanner; a batch leaves out what the scan of the last merged batch has read ([how](#the-secret-scan-of-a-batch)); beside the static gates since 26 December 2026; the aggregate waits for it | 90 min |
| `static` (not a test shard) | `quality · static gates` | The preconditions that used to run before the gate shard's tests: the l10n and codegen drift gates, `dart analyze --fatal-infos` and the browser proof (#3475): the start of the app, and the till's offline sales on the browser's own storage (#4967); the aggregate waits for it | 30 min |
| `packages` (not a test shard) | `quality · packages` | Every package of `packages/` that has tests: resolved, analyzed and tested on its own; the aggregate waits for it | 20 min |
| `gate` | `quality · test · gates` | All `test/**/*_test.dart` outside `test/features/`, except `test/core/`, `test/app/`, `test/a11y/` and `test/ux/`; includes lint, tool, i18n and perf tests, the demo files from `demo_h` to `demo_l` and from `demo_s` up to `demo_studio`, and `test/ux/demo_*`, `nested_*`, `invoic*` and `billing_*` | 30 min |
| `gate2` | `quality · test · UX` | `test/ux/` and `test/app/desk_measures_test.dart`, except the files of `test/ux/` that another shard names | 30 min |
| `money` | `quality · test · money a-m` | `test/features/money/` files whose path under it sorts before `n` and `test/ux/desk_guard_money_pages*` | 45 min |
| `reservations` | `quality · test · reservations` | `test/features/reservations/`, `test/features/sessions/`, `test/features/stock/`, `test/a11y/`, `test/app/shell/`, `test/ux/desk_guard_rest_pages*` and `test/ux/desk_guard_settings_pages*` | 30 min |
| `money2` | `quality · test · money n-z, me and auth` | `test/features/money/` files from `n` on, `test/features/me/` and `auth/` | 40 min |
| `workspace` | `quality · test · workspace` | `test/features/workspace/` and the demo files from `demo_m` to `demo_r` | 40 min |
| `rest` | `quality · test · other features` | All remaining feature tests, including `events/`; the tests of the calendar board: `test/app/calendar/` and `test/core/ui/board/` | 40 min |
| `core` | `quality · test · core, app, profile and a11y` | `test/core/`, `test/app/` and `test/features/profile/`, except what the shards above take | 40 min |

The limits in the table hold for files that run in bundles. In the nightly run, and in a run started with `bundle=off`, every file runs alone and takes two to three times as long; there UX, the gates and core have 60 minutes, and every other test shard has 90.

On 30 December 2026, #5778 moved role walks back to UX and moved sessions and stock from other features to reservations. In batches 338–340 the median job times were 19m01s for money a–m versus 12m40s for UX, and 17m32s for other features versus 12m48s for reservations. The file timing table records 301 seconds and 218 seconds respectively for the two moves. Files run in parallel, so these sums cannot predict elapsed savings.

For the next three full batches compare the time from classification to the last test finishing, each group's duration and the lowest free memory in its log. Also record when the secret scan ends and when coverage starts. Coverage waits for every prerequisite, and a runner may start later still. If a receiving group runs out of memory or becomes slower than the previous bottleneck, revert the corresponding routing change and its tests together. The same routing function selects tests for full runs and decides which groups a scoped recheck needs.

Within a shard the files run in bundles of similar length, cut by the seconds one complete run measured ([`tool/test_bundles/seconds.txt`](https://github.com/fdittgen-png/deskilo/blob/master/tool/test_bundles/seconds.txt); its header says how to refresh it). A file that is not listed is estimated from the length of its source. A test process says `MEMORY STEP` in the log, under the test that has just ended, whenever its size has moved by 300 MB; the largest steps name the test that needs the memory of the runner.

A new root test directory defaults to `gate`; a new feature directory defaults to `rest`. The aggregate independently walks the test tree and proves that every required file is assigned exactly once. Database-backed topology execution additionally runs in the database job with its stack configuration.

Before its selected tests, `gate` also:

The first check installs Gitleaks 8.30.1 from a versioned archive with a committed SHA-256, then scans the current source tree and every commit in the PR range. A credential introduced and removed within the same PR still fails. Findings are redacted. `.gitleaks.toml` extends the default rules; its fixture exceptions require both the exact path and synthetic value. It does not exempt whole test folders.

#### The secret scan of a batch

Batches are squashed into `master`, and each stands on the head of the one before. The range of a batch therefore holds the commits of all earlier batches, which their own scans have read. `scripts/secret_scan.sh` leaves out what the last merged batch holds (#5856) when all of this is true, each asked and none assumed:

- the pull request comes from a `milestone/*` branch of this repository;
- the last commit of the last merged batch, a merged pull request of this repository, is part of this one;
- the job `quality · secret scan` was green on exactly that commit, in a run of the pull request. A run started by hand or by a push reads the files and no commits, so it does not count;
- `.gitleaks.toml`, `.gitleaksignore`, `scripts/secret_scan.sh` and `scripts/install_gitleaks.sh`, which names the scanner's version, are the same since that commit, also on `master`: a change that was taken back there counts.

One of them is not true, or the host does not answer: the whole range is read, as for every other pull request. The log and the summary of the run say after which commit the scan starts and why, and how many commits are read. A change of the rules, of the scanner or of the script thus reads the whole range once, in the first batch that has it; that took 27 minutes on 31 December 2026 and takes longer with every batch, which is what the 90 minutes of the job are for. A scan whose commits could not all be read is red, because the next batch relies on its green.

[Nightly · Secret scan of the whole history](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/secret-history.yml) reads every commit of `master` and of the open batches once a week, and no pull request waits for it.

**Gradle** (#3473): the Android workflows restore the pinned Gradle distribution through [`.github/actions/gradle-cache`](https://github.com/fdittgen-png/deskilo/blob/master/.github/actions/gradle-cache/action.yml). `scripts/install_gradle.sh` compares the cached archive with `distributionSha256Sum` of `gradle-wrapper.properties` on every run (the wrapper checks that digest only when it downloads), then rebuilds the wrapper's own directory from the verified archive; a bad cached archive is downloaded again, a bad download is refused. The dependency cache (`~/.gradle/caches`) is an availability optimisation, not an integrity control: `android-boot` (saved on `master`) and the F-Droid PR gate restore it; no workflow whose output is installed or signed (`dev-apk`, Play, F-Droid release) restores it, they take the verified distribution only. A ref that does not hold the cache action builds without it, with a warning.

1. Resolves dependencies with the pinned SDK and lockfile-keyed package cache.
2. Runs `dart run tool/build_arb.dart` and `dart run tool/build_l10n.dart`, rejecting uncommitted localization drift.
3. Runs `scripts/generated_drift.sh` around `build_runner`, rejecting changed `.g.dart` or `.freezed.dart` output.
4. Tests the push transport package. Separately resolves, analyzes with fatal infos, and tests the pure-Dart document model, PDF, document editor, task recording, and asset gzip packages.
5. Runs `dart analyze --fatal-infos` for the app tree.

Each shard invokes `flutter test --coverage` with runner-core concurrency and records its actual exit status, JSON test stream, and LCOV coverage. Its envelope identifies the candidate, run ID, run attempt, shard selection, runtime profile, and evidence hashes. Missing, incomplete, duplicated, stale, or mismatched evidence makes the aggregate fail.

### Coverage and discipline rows

The aggregate merges validated shard coverage. [`scripts/coverage_gate.sh`](https://github.com/fdittgen-png/deskilo/blob/master/scripts/coverage_gate.sh) then validates LCOV structure before computing percentages and enforces:

| Scope | Minimum measured line coverage |
| --- | --- |
| Domain | 85% |
| Presentation | 80% |
| `lib/core/` | 75% |
| All `lib/` | 65% |

Missing layer evidence fails. The data layer has no separate percentage floor; its database behavior is tested against real queries. These are regression floors, not targets to lower when a candidate fails.

**Country coverage** (#3516) is a second row of the same job, read from the same merged LCOV with no second test run: every changed line of a `lib/` file that holds an ISO country-code literal must be run by some test. `tool/country_coverage.dart` reads the diff between the candidate and its first parent, judges a literal on its own lines (or on the first line of its statement when it sits on a continuation line), ignores a literal no coverage record can reach (a `const` set), and reports a changed file no test loaded. No LCOV, an unusable LCOV, an unreadable base or a tree that is not the candidate fail the row; they are never a pass. The jurisdiction add-on packages' own lines are not part of this row (they need a coverage artifact of their own).

[`.github/quality-manifest.psv`](https://github.com/fdittgen-png/deskilo/blob/master/.github/quality-manifest.psv) defines the required report rows and their evidence. Code rows cover Tests, Architecture, Security, Accessibility, Localization, MCP conformance, Privacy, and Coverage. MCP conformance marks its required tests strict: skipped security evidence cannot count as a pass. The report rejects missing or unrecognized rows rather than silently dropping a renamed discipline.

Many evidence-producing steps use `continue-on-error` to collect the remaining results. Their **outcomes are checked by a final gate**; that flag does not excuse the failure. Timings and the advisory protection inspection are explicitly informational.

## Database verification

The `quality · database` job has a **40-minute timeout**. It uses the [local-stack composite action](https://github.com/fdittgen-png/deskilo/blob/master/.github/actions/local-stack/action.yml), Supabase CLI **2.118.0**, and Deno **v2.x** in this snapshot. This work uses ephemeral runner databases; it does not deploy the application's production schema.

The normal stack starts once. `supabase start` replays the migrations from an empty database and publishes its database URL to the following checks. Supabase images are pulled from **GHCR authenticated as the workflow job**, which grants `packages: read`; registry authentication failures are reported rather than falling back to an anonymous image quota.

A database that is made for a test or a walk calls no server. The migrations leave the address of the reference installation's functions in `push_config`; whoever replays them runs `scripts/calls_nobody.sql` directly after, which empties the row. The composite action does it for every stack it starts, and so do the upgrade checks, the recovery drill and `db.py`. A test that needs an address sets one that ends in `.test` or `.example`. `test/lint/test_database_calls_nobody_test.dart` names a place that replays the migrations and leaves the step out.

The work runs as five parallel jobs, each on a replayed stack of its own: the disciplines (`quality · database`), the scripts that need two real sessions, side by side (`quality · database races`: Concurrency, Conditional writes and MCP races, and with them the check of Posted documents), the instance lifecycle (`quality · database lifecycle`), the populated upgrade (`quality · database archive`) and the physical topology (`quality · database topology`).

| Discipline / step | Evidence it supplies |
| --- | --- |
| Migration safety | Every checked-in migration can replay from empty |
| Database disciplines | pgTAP suite, including tenant isolation, financial invariants, permissions, and query/index budgets |
| Policy drift | Effective policies match what the migrations declare |
| Effective contract | Replayed routines, grants, constraints, and triggers match the committed contract |
| Concurrency | Separate sessions race for a seat and conditional snapshot writes; exactly the permitted outcome wins |
| Conditional writes | Two owners attempting a feature-map decision are serialized; the rival stale decision is refused |
| Payments | The actual payment handler admits the member's intent and refuses unauthorized callers |
| Payment settlement | Stripe, PayPal, Mollie, and Wero handlers exercise signatures, identity/amount checks, retries, duplicate or concurrent delivery, and reconciliation |
| MCP token containment | A delegated token is constrained to the MCP facade through real PostgREST; native sessions retain their own behavior |
| Restore drill | Seed, make a backup and bring it into a new installation with `scripts/backup.py`, compare every table, reconcile, and count the rows that belong to a record of another business |
| MCP races | Concurrent booking, void, subscription, and member decisions preserve their idempotency and authorization rules |
| Posted documents | Every write tried on the posted rows the pgTAP suite makes: the owner and a delegated token change nothing; what the server's role can still change is listed with its reason (`scripts/posted_documents_check.sh`) |
| Instance lifecycle | Empty installation, interruption/resume, upgrade, foreign-table refusal, migration markers, and doctor isolation |
| Archive preservation | Upgrade a populated historical instance while preserving signed fields, hashes, postings, and the unverifiable state of legacy material; catch a destructive control. A second run stages the archive at 0689 with a prepared e-invoice attempt and an accepted one with its receipt in flight, and upgrades 0690..tip over them (#3338 row 8) |
| Physical topology | Real P, W-A, and W-B instances exercise account/profile and workspace paths over signed HTTP, including outages and late answers |
| MCP coverage evidence | Required pgTAP files actually ran and passed for this candidate, according to the MCP evidence map |

See the exact commands and conditions in [the database job](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/quality.yml), especially `scripts/contract_check.sh`, `scripts/edge_payment_check.sh`, `scripts/db_race_check.sh`, `scripts/instance_lifecycle_check.sh`, and `scripts/populated_upgrade_check.sh`.

The data dictionary is regenerated from the replay, but **dictionary drift is advisory**. The separate refresh workflow updates documentation after merge. A mismatch in the effective database contract is a blocking failure.

### Fixture ordering and physical faults

pgTAP fixtures use transactions with rollback. Race scripts isolate or clean their own records. The restore seed remains in the shared database, so it runs after checks expecting only their own rows; lifecycle and populated-upgrade drills use separate databases in their prescribed order. A new database check should attach to the existing stack, not start another ordinary stack.

Physical topology is the intentional exception: P and W-B are additional independent stacks, alongside the main stack as W-A. Each has its own Postgres, Auth, Storage, identity, ports, volumes, and JWT secret. They prove separation that three schemas on one database could not prove.

`scripts/topology_stacks.sh` prepares, seeds, faults, restores, and stops those stacks. Fault cases pause or stop a selected API gateway; serial execution of the fault and personal-directory tests prevents one case from breaking a neighboring test's stack. Cleanup runs with `always()`.

### Migration drafts and readiness

A later migration draft can already provide useful pgTAP and contract evidence while its preceding migration waits to merge. A sequence gap can independently fail the project-scale and lifecycle marker checks. Read **all** database verdicts: a gap is not an explanation for unrelated authorization, contract, or fixture errors.

Before making a migration candidate ready, bring in the landed predecessor, regenerate the applicable outputs, and inspect fresh evidence for the resulting head. With multiple MCP migrations, the later migration's catalogue seed must be regenerated from the **merged** `contracts/mcp/operations.json`; otherwise it can erase an earlier migration's operations. Already applied migrations also require the project's migration coordination rules, rather than casually changing deployed SQL.

## Other validation workflows

| Workflow and source | Triggers | What runs and what a green result means |
| --- | --- | --- |
| [CI · Android boot check](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/android-boot.yml) | Relevant `master` pushes (`lib/main.dart`, app/core, Android, dependencies, integration tests, or this workflow); manual dispatch | Builds an R8-shrunk x64 release APK and installs it on an API 34 x86_64 Pixel 6 emulator. Checks cold-launch process survival after 15 seconds, background entry, and resume. Startup `TotalTime` has a 12,000 ms budget; implausibly small APKs fail. It is not a full device journey suite. Timeout 30 min. |
| [CI · F-Droid no-GMS audit](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/fdroid-foss.yml) | Path-filtered PRs/master pushes affecting push packages, `pubspec.yaml`, or push code; PRs also include F-Droid recipe and workflow paths; manual dispatch | Swaps in the libre push package as the F-Droid recipe does, regenerates, analyzes and tests that flavor, builds the release APK, inspects DEX for Google Play Services/Firebase, and rejects an extra signing block. Timeout 50 min. |
| [CI · E-invoice validators](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/einvoice-validate.yml) | Money-domain/validator PRs and master pushes; sample-test and workflow paths additionally select PRs; every day; manual dispatch | Generates samples through the app's writers and runs pinned official validators. KoSIT covers EN 16931/XRechnung/Peppol, Mustang covers Factur-X including the French CIUS handling, and schemas cover SdI/KSeF. Green means that samples were validated and none was rejected; the title of the summary names each country that was **not** validated, see [below](#the-e-invoice-validators-and-a-server-that-does-not-answer). Inspect the validator report for the exact format and rule. Timeout 30 min. |
| [CI · SAF-T schemas](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/saft-validate.yml) | Money-domain, SAF-T fixture/tool PRs and master pushes; sample-test/workflow paths additionally select PRs; manual dispatch | Builds profile samples and validates against SHA-256-pinned schemas: Norway 1.30, Luxembourg FAIA 2.01, Denmark 2.1, Romania D406 2.4.9. The OECD-full structural check uses Luxembourg's published OECD-namespace tree; it is not a separate OECD certification. Timeout 20 min. |
| [CI · VAT filing schemas](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/vat-filing-validate.yml) | Money-domain, VAT fixture/tool PRs and master pushes; named sample tests/workflow additionally select PRs; manual dispatch | Generates VAT samples, checks pinned authority files, and validates Italian LIPE, Spanish SII, and Swiss eCH-0217 XML. Spanish Modelo 303 and normalized register designs are exercised by Dart tests with pinned reference spreadsheets. Timeout 20 min. |
| [Publish · Edge functions](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/edge-functions.yml) | PRs affecting `supabase/functions/`, `contracts/mcp/`, or the workflow; manual dispatch | `deno check` for every function and Deno tests, with the MCP endpoint suite and a nonempty executed-test result required. PRs only validate. Deploy requires manual `deploy=true`, a function slug or `all`, and configured Supabase credentials. Merging function code alone does not deploy it. |
| [Publish · Web app (GitHub Pages)](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/web.yml) | Every PR, with the shared classifier deciding browser relevance; manual dispatch; reusable release call | Builds the pinned candidate, checks Chromium offline task storage, adds the SPA fallback, and publishes a downloadable artifact. PRs never deploy. Pages deployment requires a successful build, a non-PR event, and `deploy=true`. Build timeout 30 min. |

Path filters are literal YAML rules, not transitive dependency analysis. An apparently relevant edit outside a workflow's listed paths does not automatically start that specialized workflow; use its manual dispatch when additional evidence is needed.

### The e-invoice validators and a server that does not answer

`tool/einvoice/validate.sh` loads each validator and schema from the server of its publisher and checks it against a pinned SHA-256. A server gets two attempts in all, together under two minutes. When it stays silent, only the samples that need its files are left out; every other country is validated.

- **Green** — at least one sample was validated and none was rejected. A gap stands in the title of the summary ("not validated: Poland, FA(3)"), in the table per country and format with the reason, and in one notice per country.
- **Red on every run** — a sample was rejected, a file has another checksum than the pinned one, or nothing was validated at all.
- **Red on the daily run only** (03:50 UTC, on `master`) — a country was not validated for 7 days in a row. Look whether the publisher moved the file; a new address is good only with the pinned checksum.

A file that was loaded once stays in the workflow's cache under its checksum, also when the script changes, and is used without asking its server; the summary gives the day it was loaded. The last day of each country is kept in a small cache that only the daily run writes. When GitHub drops that cache, the count starts again.

## Previews of a branch

Two dispatched workflows answer before a branch is handed in. They gate nothing; the Quality run stays the gate. A branch with a migration, or one with more than 500 picked test files, needs no lint preview: its merge run repeats all of it, and the [local check](#local-preparation-and-maintenance) finds the same faults before. Only when the development machine is busy does that check hand its tests to a lint preview. Such a branch needs no database preview either: the check runs the migrations and pgTAP itself. The database preview is for a race script, or for a check that could not answer.

| Workflow | What it runs |
| --- | --- |
| [Tools · Lint preview](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/lint-preview.yml) | One job runs `test/lint`, `test/i18n` and the test files or folders given with `-f picks="..."`, bundled into a few test processes as the merge run bundles them. Beside it a second job runs every static gate, each to its end. One run answers for all of it, and a red one ends with a summary that names each failing test and its reason. `-f crosscut=true` adds the cross-cutting folders, for a change of presentation, the app shell or a route that merges without a merge run; `-f parts=1` to `6` says on how many runners the tests run: two by default, about 170 files each. With `-f paths="..."` it runs those paths and nothing else. With `-f day="2027-01-01 08:30"` its tests believe in that day, UTC |
| [Tools · Database preview](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/db-preview.yml) | The migration replay, the policies, the effective contract and pgTAP, as `quality · database` runs them, and race scripts on request. With `-f day="2027-01-01 08:30"` the pgTAP files believe in that day, UTC: the proof for a repair of a test that failed on a certain day |

pgTAP runs four files at a time and the race scripts run six at a time, each on a copy of the replayed database that nothing else uses meanwhile (`scripts/lib/db_copies.sh`): in one database they would wait for each other's locks and sequences. The nightly run takes the pgTAP files one after another in the database itself, so a file that leaves something behind still shows. On the copies, a pgTAP file that runs longer than three minutes is named once a minute with its query, what it waits for and who blocks it, the first time also with the row counts the planner knows of the ten largest tables; after fifteen minutes it is stopped with the same words and is red. The ten slowest files stand at the end of the output (`scripts/lib/pgtap_watch.sh`). A new race script is named in `scripts/races_run.sh`; a test fails when it is missing there. The check of posted documents is in that list too: it has one session and works while the others wait. `-f race=posted_documents_check.sh` runs it alone in a database preview. So are the [made-up days](https://github.com/fdittgen-png/deskilo/blob/master/docs/testing/MADE_UP_DAYS.md) (`scripts/made_up_days_check.sh`): two short runs on every merge, ten new ones in the night. The check with lists of a real size (`scripts/take_on_volume_check.sh`) measures how long one call takes, so the nightly run starts it when all the others are done. After it comes [an upgrade that breaks](https://github.com/fdittgen-png/deskilo/blob/master/docs/testing/BROKEN_UPGRADE.md) (`scripts/broken_upgrade_check.sh`), which measures the way back. The last is the check that an upgraded server equals a new one (`scripts/upgrade_equivalence_check.sh`, about three minutes): it compares every definition of the two, and tries each migration that rewrites an existing function on a function without the text it looks for. One that goes on without a word is red, unless a later migration does its work. `-f race=upgrade_equivalence_check.sh` runs it in a database preview.

## Efficiency of the checks

The checks are measured every few hours, on GitHub and on the development machine, and changed when they waste time or miss something. Four questions decide what to change:

1. **What is the slowest job?** Only the slowest job sets how long a run takes. Split it or remove its waits before touching the others.
2. **Does a job wait for a runner?** The repository runs 20 jobs at once. Once they are all busy, repeated work delays everybody: a run started beside another one must not repeat its jobs.
3. **Would a cheaper, earlier check have caught this red?** If so, that check belongs in the preview.
4. **Does a test skip itself where it matters?** A skip in the preview turns into a red on the merge run.

No change may drop a test. A new layout is proven by a full run on its own branch, and its effect is measured afterwards on real runs.

| Date | Measured | Change |
| --- | --- | --- |
| 21 December 2026 | Every job that needs the Git history spent 2 to 2.5 minutes downloading old file contents | The checkout fetches the commits and reads file contents only when needed |
| 21 December 2026 | The database job took 19 minutes, 7 of them two-session scripts that run one after the other | Those scripts have a job and a stack of their own |
| 21 December 2026 | One pgTAP file ran 164 seconds alone while all others were done | Its bulk bookings are seeded without the row triggers it does not test |
| 21 December 2026 | The UX shard ran 2,720 test-seconds, the lightest shard 700 | The desk page guards run in the two lightest shards |
| 21 December 2026 | A lint preview took 18 minutes, 16 of them UX walks in one job; a run for given paths repeated all eight other jobs | The heavy folders run in parts, and a run for given paths runs only those |
| 21 December 2026 | The workspace shard lost its runner three times: four test processes at once, two of them with demo journeys that peak near 3 GB, on a 16 GB runner | That shard runs three processes, and every shard prints its lowest free memory below 4 GB |
| 21 December 2026 | The comparison of restated migrations with `master` skipped itself in the preview | The preview has the history it needs |
| 21 December 2026 | A preview spent 58 of its 80 job-minutes and ten of its fourteen runners on folders the merge run repeats; they alone caught 7 reds in 200 previews, while 222 of 606 jobs waited more than 3 minutes for a runner | The cross-cutting folders run in a preview on request only |
| 21 December 2026 | The database lifecycle job (15 to 17 minutes) and the static gates (13) were the longest jobs of a merge run | The physical topology and the package suites have jobs of their own |
| 21 December 2026 | After the lighter checkout, the secret scan of a batch took 8 minutes instead of 1: it fetched file contents commit by commit | The scan asks for all contents of the range at once |
| 21 December 2026 | A migration item waited 10 to 16 minutes for a database check before its merge run started, and that run repeats the check | Both start together; a red database check still stops the merge run |
| 21 December 2026 | A change that reaches every test but no database work ran all database jobs | Its merge run stands them down on the classifier's verdict |
| 21 December 2026 | Of 51 merged items without a migration, 39 ran all four database jobs, most of them only because the topology tests import app code | The topology has a verdict of its own: 11 of the 51 run all four, 20 the topology alone, 20 none |
| 21 December 2026 | A browser that never answered held a job for 21 minutes, until the job's limit ended a merge run that was green everywhere else | The browser start has 3 minutes and one more try; a job that only reached its limit runs once more |
| 21 December 2026 | 27 of 44 red previews were a generated file nobody had rebuilt (20) or the code-health baseline (7) | The commands that start a check rebuild what the change makes stale and read the code health first, in about a minute |
| 22 December 2026 | On the development machine 59 of 724 test runs named 100 files or more; they took 1,037 of the day's 1,728 test minutes, and the sessions waited 709 minutes for the test slot | One command runs the analyzer, the lint folder and every picked test bundled: under 6 minutes instead of 18 to 25. The test guard refuses more than 40 separately started files |
| 22 December 2026 | A branch with a migration was checked three times: on the development machine, in a lint preview and in its merge run | The local check stands in for the lint preview wherever a merge run follows |
| 22 December 2026 | A trigger function that called a helper only the server may call cost an item two database previews | The SQL check, which needs no database and takes seconds, names it |
| 22 December 2026 | A lint preview started one job per shard and compiled every picked test file on its own | The picked tests run bundled in one or a few jobs: the same 325 files took 11.7 job-minutes instead of 20.6 |
| 22 December 2026 | The longest jobs of a merge run ended minutes after the others: the test files were divided by their number, and one database job restored every old archive after its installation tests | The files are divided by their measured seconds, and the archives have a job of their own |
| 22 December 2026 | Three checks waited for the one long test slot of the development machine, a single test file for ten minutes; a run that the memory guard had stopped began again with every file alone, 30 minutes instead of 6 | Smaller bundles, no lone second start, short runs first, and a check that finds the slot taken sends its tests to CI |
| 22 December 2026 | The database tests shared one database, so those that lock or count ran alone after the others, and the two-session scripts ran one after another: 6 to 7 minutes each in every merge run | Every test file and every script has a copy of the replayed database to itself: 3.6 and 1.7 minutes. More copies are no faster, because the runner's processor is the limit |
| 22 December 2026 | Two jobs in a row decided what a merge run has to do, and each waited for a free runner, 3.7 minutes in one run, before a database job could start | One job decides both |
| 22 December 2026 | The slowest test job of a merge run ended two minutes after the others: its tests measured the whole code again in every file, compiled the same small tool for every start, and the longest files began last | Measured once in a process, compiled once from the second start on, the longest files first |
| 22 December 2026 | Starting the longest first put three bundles of demo journeys side by side: the free memory of the `workspace` tests fell from 1.2 GB or more to 0.4 GB, and in one batch the runner ran out of it twice and was shut down | Bundles of neighbouring files start in different rounds, so one bundle of demo journeys runs at a time |
| 22 December 2026 | The tests chosen for a branch followed imports and scripts only, so a test that reads a workflow or a document by its path ran first in the merge run, and was red there twice | The choice follows every file a test names |
| 22 December 2026 | The check that tries every forbidden write on posted documents takes two minutes and ran only by hand | It runs beside the two-session scripts, which mostly wait, and has a row in the quality report |
| 22 December 2026 | 42 of 117 lint previews of a day were red, 29 of them only by a source rule or the analyzer, told after 10 to 20 minutes | The source rules run on the development machine on plain Dart, in 2 to 5 minutes, and stop the preview when one is red |
| 22 December 2026 | 37 of 110 database previews of a day were red: SQL ran for the first time in CI, 5 minutes a try, and its snapshots were copied back by hand | A database on the development machine replays the migrations, writes the snapshots and runs pgTAP. It gives the answer of CI for 884 of 886 files, and found 38 of that day's 39 red commits |
| 22 December 2026 | 9 of the 13 red lint previews that no rule explained missed an entry in a list: a new route in the route golden, a migration in the upgrade fixtures | The tests that hold these lists run on the development machine before a preview is dispatched |
| 23 December 2026 | One whole run of the source rules took 2 GB of the development machine, so only one was allowed at a time; a second check gave up after five minutes, went on to CI without that verdict and was red there | The rule files are compiled once for both processes, which halves the memory, and two runs go side by side. Two rules that searched the whole code again for every name, or copied a list for every file, read it once: 28 seconds became 3 |
| 23 December 2026 | In 15 hours the test guard of the development machine stopped 87 runs that were 5 to 540 MB above their memory limit, while 40 to 75 % of the memory was free, and each of them ran again | While half of the memory is free, a run may go a fifth above its limit: one stop in the hour after |
| 23 December 2026 | A sentence was reworded, and a test in another folder that looks for the old words was red in the merge run only | Every English text a change takes away is looked up in the tests, and the files that still hold it join the picked tests |
| 23 December 2026 | A fault that only a browser shows (a search box that lost its text while a screen reader was on) reached the main branch, and the walk of the night would have told it a day later | Every batch is walked in a browser beside its checks. It takes 28 minutes and nothing waits for it; what it finds is repaired in the batch that is open |
| 23 December 2026 | Two previews were red by an import that a new export in another file had made unnecessary, and two by a text with a bare count in it: whoever works here analyses the changed files only | A look of one second names such imports, and the test of the plural forms runs here when a text changes, both before a preview is dispatched |
| 23 December 2026 | A second preview of a branch that was already green found nothing in 26 of 26 cases of two days, at about 43 machine-minutes each, while one job in four waited more than three minutes for a machine | What little came since the green run is proved on the development machine, in about four minutes. CI is asked again when a file that every page uses, a part of the app new to the branch, or more than 20 files changed |
| 24 December 2026 | A drawing moved to another file, and a test in another folder that reads the old file as text was red in the merge run only | The choice of tests also follows every source file a test reads as text |
| 24 December 2026 | A database job whose runner had not started ran again and was green. The report of that second attempt found the results of the four database jobs that had stood down, could not unpack them over each other, and the run stayed red | Each result of an earlier attempt is unpacked in a folder of its own, and never replaces one of the present attempt |
| 24 December 2026 | Every merge writes the generated texts anew. Between two tidyings the shared clone of the development machine gathered 42,000 loose objects, 6.6 GB | It is tidied twice a day, in four minutes |
| 24 December 2026 | A debug build writes every provider event into a log for Riverpod's developer tool, and the log holds the app of every test that has ended. A file of 20 whole-app tests grew past 3 GB and was stopped after 14 of them; on a runner, four processes of such tests left 0.4 GB free | The test configuration empties the log after each test, and a test of the whole app answers the app's questions to the device. The same file ends at 1.5 GB, and a test of its own notices when something holds an app again |
| 24 December 2026 | Of the last eleven red checks on the development machine that named a test, ten were red by a source rule. The rule itself answers in two minutes, but the check told it with the long tests, after twelve | The source rules and the analyzer come first and end a red check. The long tests leave out what the rules have shown green: 122 files instead of 409, and a green check of 508 seconds instead of 643 |
| 24 December 2026 | A provider whose body changes needs a new hash in its generated file, and the generator takes 3 GB for it. Of the 132 generated provider files that changed within a month, 93 differed in hashes alone | A small tool writes the hash in five seconds, in all 93 cases as the generator had done. The generator runs when the tool names a provider: its parameters, its type or its description changed |
| 24 December 2026 | One change of the lines of an invoice stopped four journeys of the browser walk. They run at night and for a batch, so the change had been merged for hours when they said so | A change that takes away or moves a word a journey taps or reads has that journey walked beside its own check. Of the 154 changes before, 18 would have had one or more |
| 24 December 2026 | The shard with the money tests from `n` on, Me and signing in had 839 MB left at its lowest, on a runner of 16 GB | It runs three processes, like the workspace shard. Other shards take longer, so the merge run does not. A part of a preview with more than 300 test files does the same: with four, one had 199 MB left and was stopped |
| 24 December 2026 | The core shard ran out of memory three times within an hour: a new calendar board had brought 15 test files that need much of it, and 145 to 180 MB were left | It runs three processes too, and the tests of that board run with the other features, whose runner has more than 4 GB free |
| 25 December 2026 | A database test books "for tomorrow". When tomorrow was a Saturday it was red for everybody, from midnight on. Run on other days, six more had a day in them on which they would have gone red: the first of January, the end of January, the change to summer time | Those tests take their days from the day they run on. The nightly run believes it is two weeks later, so the next one is named while nobody waits for it; `-f day="2027-01-01 08:30"` asks a database preview, a lint preview or a Quality run for any day |
| 25 December 2026 | The shard with the money tests from `a` to `m` had 2.4 GB or more left at its lowest until new tests of the bank reconciliation came; in the nine batches after them it had 0.6 to 1.4 GB, with four test processes | It runs three processes, like the other shards whose tests need much memory. The job takes some minutes longer |
| 26 December 2026 | The job with three database stacks looks for the names of its tests in its own log, so that a file left out is seen. All 30 had passed, but two files ran side by side, and a test that starts while another one runs is counted in the log and not always named. The job was red | These files run one after another; together they take some seconds. A test holds this for every run whose log is searched |
| 26 December 2026 | The secret scan reads every commit of a pull request, and a batch holds thousands: 10 to 14 of the 20 to 25 minutes of the static gates, which so ended after the longest test shard in three batches running | The scan is unchanged and has a job of its own beside them |
| 26 December 2026 | The rule that every test file has a runner listed the whole working copy, and was red when a test run beside it removed its folder of results in that moment | It no longer enters the folders it does not count |
| 26 December 2026 | The registry of the server images answered 503 for a quarter of a minute, and a journey of the browser walk was red because its local server did not start | An answer of that kind starts the server again, up to three times, as a fault of the network of the runner does |
| 26 December 2026 | The tests of money n to z, me and auth had less free memory from batch to batch: 1,538, 1,115 and 1,081 MB at the lowest. A test process grows with every file of its bundle, and two of them stood at 4 GB at once | Twelve bundles instead of nine for this group; three processes as before |
| 27 December 2026 | Items merge side by side, and an item proved on one state of the integration branch joins a newer one | The merge queue checks the merged commit before it pushes it, see [below](#the-merged-commit). The first trials took 2.5 to 4.5 minutes, and seconds when nothing new had come |
| 27 December 2026 | The tests of core, app, profile and accessibility had 1,032 and 966 MB of free memory at the lowest, in a job of 12 minutes | Twelve bundles instead of nine for this group too; three processes as before |
| 27 December 2026 | The tests of the workspace had 1,199 and 1,338 MB of free memory at the lowest, in two batches one after the other | Twelve bundles instead of nine for this group too; three processes as before |
| 27 December 2026 | The tests of the other features had 1,008 and 718 MB of free memory at the lowest, in two batches one after the other; one test process grew to 5.7 GB | Twelve bundles instead of nine for this group too; three processes as before |
| 27 December 2026 | The tests of money n to z, me and auth had 1,088 and 937 MB of free memory at the lowest, with twelve bundles; one test process grew to 4.7 GB | Fifteen bundles for this group; three processes as before |
| 28 December 2026 | The tests of money n to z, me and auth had 1,579, 1,686, 769 and 984 MB of free memory at the lowest, with fifteen bundles: two test processes stood at 4 GB at once while the next bundle was compiled | Two processes instead of three for this group, in sixteen bundles. The job takes some minutes longer; the tests of the other features take longer still |
| 28 December 2026 | With two processes the tests of money n to z, me and auth kept more than 4 GB, but took 21 and 22 minutes, the longest of all groups | The demo walks (`test/ux/demo_*`, 504 test-seconds in 40 files) run with the gates, which took 12 minutes and kept more than 4 GB |
| 28 December 2026 | The run of the night starts every test file alone, and that night was slow: the tests of money n to z were cut off at 60 minutes (58 and 55 in the nights before), those of the workspace at 40 (29 and 31), and those of the other features took 57 of 60. No test was red | At night the limit is 90 minutes for money n to z and for the other features, and 60 for the workspace. Every other run keeps its limits |
| 28 December 2026 | With the demo walks the gates had 1,516 MB of free memory at the lowest, and 687 MB a batch later: 577 files ran in eight bundles, and one test process grew to 5.7 GB | Twelve bundles for this group; four processes as before |
| 28 December 2026 | The tests let the Demo go when they end, and the gates kept more than 4,096 MB of memory free, against 1,603 MB in the batch before; with the same 12 bundles they took 12.7 to 23.9 minutes, by the speed of the runner | Eight bundles again for this group; twelve return if less than 2,500 MB stay free |
| 29 December 2026 | Two jobs stood 27 and 34 minutes in `git fetch` without a line of output, one of them until its time was up; 403 of 405 fetches in 25 runs were done in 38 seconds or less | In `quality.yml` git gives up a transfer that stays below 500,000 bytes a second for 60 seconds, and the checkout tries again, three times in all; a job that three slow tries end runs again once. The secret scan has no such limit: the server packs the contents of its range for minutes without a byte, and with the limit the scan did not end in its 30 minutes. The way back: take out the `GIT_HTTP_LOW_SPEED` lines |
| 29 December 2026 | At night the money tests before `n` were cut off at 60 minutes, still passing (51 the night before), and those of the workspace took 52 of 60; no test was red | At night the limit is 90 minutes for both, as for money n to z and the other features (69 minutes that night). A limit ends a run that hangs; it does not make tests faster. Every other run keeps its limits |
| 29 December 2026 | A part of a lint preview stood 25 of its 30 minutes in `git checkout`, which brings the file contents after the fetch; `actions/checkout` tries a fetch three times, the checkout once | The lint and the database preview have the limit of `quality.yml` on their checkout. Every job of the lint preview and of `quality.yml` that brings file contents this way does a checkout that was given up once more, without the limit, so a slow transfer does not make the run red |
| 29 December 2026 | The start of a test database ended with `deadlock detected` at a migration that locks every table; no test had started, and the same job was green when repeated. A second run stopped at the same migration (1498) an hour later | The start runs once more, with a warning that names the migration and what the database log says of both processes; a second deadlock is a failure |
| 30 December 2026 | A lint preview was cancelled at its 30 minutes, and no report said which test had not ended: one test waited for itself, and 20 seconds later the runtime took all the memory while it wrote down who waits for whom | The tests of a part end after 24 minutes and the run names those that had begun and not ended. A test that takes ever more memory only a while after it passed is found by running its file together with one that merely waits |
| 31 December 2026 | Three nights were red by database tests that held only until a certain day: a batch ran them on its own date only, and the night, two weeks ahead, named them when they were on master | Each batch runs its database tests a second time as if it were 45 days later, beside its pull request (`day_batch.sh`, 6 to 13 minutes). Tried on the versions of those nights it named each of the three; 14 days ahead did not name the one of 27 December. The night keeps its two weeks |
| 1 January 2027 | A statement of a test that was being written sorted far too many rows: 25 GB of temporary files in eight minutes, and 10 GB of disk left | The machine's own database ends a statement at 4 GB of temporary files and names it. The whole suite ran with a limit of 256 MB and no file reached it |
| 1 January 2027 | A new version of `gh` prints no log with colours in it unless it is told to, so the scripts that read the logs of a run got nothing and could not tell a fault of the runner from a red of a change | `red.py`, `merge_queue.sh`, `autopilot.sh` and `ci_timings.sh` ask `gh` whether it knows the option and then use it; `test/tool/ci_logs_readable_test.dart` tries both versions |
| 2 January 2027 | Two parts of a lint preview were stopped after 24 minutes although nothing hung: the test files are dealt out by name and not by time, so one part is always the longest, 12 to 25 minutes in the same run | The tests of a part end after 28 minutes and its job after 36 |

### The merged commit

A merge run proves an item on the integration branch as it stood when the run began. By the time the run is green, other items have often merged. The merge queue then builds the merged commit and checks it on the development machine before it pushes it (`tool/factory/lead/tree_check.sh`):

1. It asks what the integration branch holds in `lib`, `test` and `supabase` that the green run did not contain. If there is nothing, it pushes at once.
2. Otherwise it runs the source rules on the merged commit, and then the test files the item itself added or changed, at most five. Tests of the whole app and files beyond the fifth are left to the run of the batch, and the log names them.
3. Green pushes the commit. Red blocks the item and pushes nothing; the item is repaired on the newest state and handed in again. No verdict, for example when there is no memory for the tests, pushes nothing either: the item stays in the queue, and after the third time a new merge run decides.

Each check leaves one line in the log of the queue: the verdict, its seconds, how many of them it waited for memory, and how often the memory guard stopped its tests. The check covers what meets in the item's own tests and in the source rules. An older test that the item does not touch can still be red on the combination; the run of the batch, which nothing bypasses, finds it.

## Scheduled health and maintenance

| Workflow | Schedule / dispatch | Operation and interpretation |
| --- | --- | --- |
| [Nightly · Secret scan of the whole history](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/secret-history.yml) | **01:40 UTC on Sundays**, or manual | Reads the files and every commit of `master`, `int/*` and `milestone/*` with the pinned scanner, where [a batch reads only what is new](#the-secret-scan-of-a-batch). Red: a credential is in the history, also when it was taken out again; it is withdrawn where it was issued. Timeout 180 min. |
| [Nightly · Browser walk](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/browser-walk.yml) | **02:10 UTC daily**, or manual (not between midnight in Paris and midnight UTC, when the test businesses are a day ahead of the database; the build job refuses it) | Walks the test businesses of `tool/web/walk` through the built web app, each journey in a job of its own on a local database of its own. Its forms are measured at three window sizes in a second window that says it is a tablet and saves nothing. Started by hand it can take only the journeys named in `journeys`. A journey that is red is walked once more. The summary has one line for each: green, marked (with the open issue it waits for), unstable (red once, then well) or red, with the step, what was expected and what was seen, and below it the forms that do not fit. A second table says what everyday tasks cost a person (fields to type in, choices, other presses, pages and sheets that open) beside what each of them is to cost one day: a task that costs more than `tool/web/walk/task_costs.json` allows turns its journey red, one that costs less asks for the lower number. After each journey `scripts/links_of_a_business.py` counts, on the database it filled, the rows that belong to a record of another business, for every link between tables that the database does not hold together itself. The run is red when a journey is red twice, when such a row was found in either attempt, or when the records could not be looked at. Each job at most 25 min. |
| [Nightly · Journey latency benchmark](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/perf-bench.yml) | **03:20 UTC daily**, or manual | Runs `flutter test tool/bench`; `scripts/perf_gate.sh` gates shape budgets such as round trips, elements, frames, retry budget, and complete evidence. Wall time is reported, not gated. Headless runner measurements do not establish device cold-start, frame timing, transition latency, or API p95. Timeout 25 min. |
| [CI · E-invoice validators](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/einvoice-validate.yml) | **03:50 UTC daily**, plus its PR/master/manual triggers | The daily run counts how long each country was not validated and is red from the seventh day; it also keeps the files of a schema server on the day it answers. |
| [CI · Quality report](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/quality.yml) | **04:30 UTC daily**, plus its PR/master/manual triggers | Full validation, including database replay, detects platform-image or dependency-environment failures between code changes. The nightly's tests believe it is two weeks later, at 23:20 UTC, when Paris already has the next day (`scripts/tests_day.sh`); the database tests run on today's date as well. The nightly code aggregate also publishes the test inventory; PRs test the inventory tool but do not generate that inventory artifact. |
| [CI · Dictionary refresh](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/dictionary-refresh.yml) | **04:40 UTC daily**, every `master` push, or manual | Replays migrations, regenerates `docs/database/dictionary.json` and its renderings, and maintains one `ci/dictionary-refresh` PR. It attempts auto-merge and explicitly dispatches quality checks, because a workflow-token push/PR does not itself start those checks. While Actions may not create pull requests, the next batch takes the branch (`tool/factory/lead/dictionary_pickup.sh`); the summary names the schema marker of the branch and of master. Timeout 30 min. |
| [Status · Known weaknesses of parts](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/known-weaknesses.yml) | **05:20 UTC daily**, or manual | Asks the public database osv.dev about the packages from pub.dev and npm in the lock files of what ships. It cannot be asked about the firmware's parts and Flutter itself. An entry that is new opens one issue, which says only that there is something to read and names the run; the run's page shows the entries, and what the database cannot tell. Red is "not asked", never "nothing found". It stops no batch. What to do with an entry: [`SECURITY.md`](https://github.com/fdittgen-png/deskilo/blob/master/SECURITY.md). |
| [Status · Instance doctor](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/instance-doctor.yml) | **07:10 UTC daily**, or manual with an optional project ref or for the rules alone | A job of its own compares the rules GitHub enforces on `master` with the committed ones: a difference ends red and keeps one issue open. The other job reads the configured live project's auth health and policy state. Public output uses sanitized levels/titles/counts. Findings open or update one issue; an unhealthy project can be reported via that issue while the workflow itself remains green. Failure to execute the doctor is a separate error. Missing credentials produce a not-configured summary, not a health verdict. |
| [Status · Edge function drift](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/edge-drift.yml) | manual only, with an optional dev project ref | Compares the functions deployed on the dev project (and each one's `verify_jwt`) with `supabase/functions`; the comparison is compiled in a step without the token. The token is the same Supabase access token the deploy workflow uses; a separate token used only for this check is an owner option. Three results: verified (green), drift (red; a deployed function the repository does not hold is only counted in the public output, never named), not verified (red: no token or ref, a ref that is not the repository variable `EDGE_DRIFT_EXPECTED_REF`, a refused token, an unreadable answer). A missing credential is never a pass. Read-only. |
| [Release · Play track upload](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/play-internal.yml) | **16:00 UTC daily**, manual, or reusable release call | Builds and uploads the scheduled internal-track candidate when configured. This is delivery automation, not merely a nightly test. |

Scheduled start times are requests to GitHub's scheduler, not guarantees of exact start or finish times. A queued run and a slow executing run have different causes.

## Release and publishing workflows

### One candidate across platforms

[Release · Train (all platforms)](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/release-train.yml) is manually dispatched with a ref, `alpha` or `production`, and optional shared notes. It resolves the ref **once** to a full commit SHA, then calls Android, iOS, macOS, Windows, and web workflows with that SHA. The web leg deploys Pages only for the production train; the iOS leg requests external TestFlight distribution.

Each release leg checks its checkout through [the source-identity action](https://github.com/fdittgen-png/deskilo/blob/master/.github/actions/source-identity/action.yml). Its evidence records the SHA, flavor, defines, and base href where applicable. The train also keeps the list of the parts of that commit, in the form of CycloneDX, as the artifact `deskilo-parts-<sha>` for 90 days, with its SHA-256 on the run's page. The always-running train report records per-leg results and reports failures through an issue and, when configured, SMTP. A multi-platform train can partially deliver before another leg fails; read every leg's outcome before deciding what to retry.

| Workflow | Entry points and outputs | Operational details |
| --- | --- | --- |
| [Release · Play track upload](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/play-internal.yml) | Schedule, manual track choice, or train; signed AAB artifact and Play upload | Uses a monotonic build number and Android upload keystore. Missing Play service-account configuration can leave a green artifact-only build; the summary distinguishes shipped from skipped. Audit tags are created only for an actual upload; a tag push failure does not undo store delivery. Timeout 30 min. |
| [Release · iOS TestFlight build](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/ios-testflight.yml) | Manual or train; App Store Connect/TestFlight build, symbols, and audit tag | Runs on `macos-15`, selects stable Xcode, resolves pods, signs through match and App Store Connect, and optionally distributes externally. Manual modes also support metadata, app creation, build attachment, and certificate repair. These are distinct operations; inspect the selected inputs. Timeout 45 min. |
| [Release · macOS DMG](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/macos-app.yml) | Relevant macOS PRs, `v*\+*` version tags, manual, or train; DMG artifact and tag-release attachment | Runs on `macos-15`. PR builds are ad-hoc/unsigned distribution checks; non-PR builds can sign and notarize when configured. The summary states what the DMG actually is. Certificate repair is a separate manual mode. Timeout 60 min. |
| [Release · Windows MSI](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/windows-msi.yml) | Relevant Windows PRs, `v*\+*` version tags, manual, or train; MSI artifact and tag-release attachment | Uses `windows-latest`, Flutter release build, and WiX packaging. EXE/MSI signing is conditional on the configured certificate. A packaging pass alone does not establish that the installer is signed. The attachment names the tag of its run (`tag_name`), so a run started by hand on a tag reaches the same release. Timeout 45 min. |
| [Publish · F-Droid release APKs](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/fdroid-release.yml) | Manual ref, release tag, and expected signing-certificate hash | Builds the libre ABIs, rebuilds arm64 to check repeatability, rejects device filters and unexpected signing certificates, then uploads release assets. Independent of the no-GMS audit and the main release train. Timeout 90 min. |
| [Publish · Web app (GitHub Pages)](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/web.yml) | PR validation, manual build/deploy, or train | A normal downloadable build uses base href `/`; a Pages deployment uses `/<repository>/`. The source-identity artifact records it. A successful artifact build is separate from a successful Pages deployment. |
| [Publish · GoDaddy site package](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/godaddy-site.yml) | Manual ref, site URL, and `push` option; site ZIP | Builds the web app, lays it out in a folder named after its commit, assembles the hosting package with `tool/site/build_site.mjs` and smoke-tests it. The check says that the server of the package answers every file of `FILES.txt` with the digest it was built with, that a returning browser runs only the new build, and that the task workbench opens without a network. It says nothing about the live host: `scripts/live_site_check.sh https://www.deskilo.org`, run by hand and without any access, names the commit served there and compares every file. The tools are those of the dispatched revision, so an older commit published again gets the same layout. With `push=true` (the default), a job of its own, the only one with write access, commits the tried package to `hosting/godaddy` and updates a rolling release. Build/package/browser/publish timeouts 40/20/15/15 min. |
| [Publish · Play Store listing](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/play-listing.yml) | Manual, with optional `dry_run` | Synchronizes store text and graphics. The default is a committed store edit; `dry_run=true` validates without committing. No app binary is built here. |
| [Publish · Wiki pages](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/wiki.yml) | Every `master` push that changes `docs/wiki`; manual, with optional `overwrite` | Copies the pages and the pictures they show from `docs/wiki` to this wiki (`scripts/publish_wiki.py`). A page is replaced only when its content is one that `docs/wiki` has held at some time. Any other content was written on the wiki itself: it stays, the run names it, copies the rest and ends red. What exists only on the wiki is named and never deleted. A link to a missing page, a missing picture or a page that the sidebar does not list stops the copy; a test says so before the merge. |
| [Status · Play track availability](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/play-availability.yml) | Manual track inspection | Read-only with default options. Explicit options can set countries, retire every release on a track, remove drafts, or move tester groups. The `Status` prefix does not make those selected options read-only. Timeout 10 min. |
| [Tools · Add iOS TestFlight tester](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/ios-testers.yml) | Manual tester/group inputs | Invites testers or creates an external group through App Store Connect; resend can replace a pending invitation. This changes tester access and can send invitation email. Timeout 15 min. |
| [Tools · Dev APK (sideload)](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/dev-apk.yml) | Manual ref | Builds an arm64 **debug APK** and retains it for 14 days. It is a sideload/testing utility, not evidence of the signed store build. Timeout 30 min. |

### The file that sets up a server

Every app carries one file with all migrations and server functions; the app sets up and checks a server with it. No job prepares it and nobody commits it. `flutter build` and `flutter test` run the package `packages/deskilo_asset_gzip` for the asset `assets/instance/bundle.json`: it makes the file from `supabase/` and packs it. In the repository a small fixed file stands at that place.

- **The build ends with an error**, and a sentence that says what to do, when `supabase/migrations` or `supabase/functions` is missing or empty, when the newest migration is not `requiredSchemaVersion`, and when anything but the small file stands in the repository.
- **A second build in the same folder is never stale.** The package names every file it read and the folders it listed. Flutter finds no file under the name of a folder and therefore makes the assets again each time; a new migration or a new file of a function is taken up.
- **Each job that hands on an app checks the finished package** before it uploads: `dart run tool/check_packaged_bundle.dart <package>` compares the file in it with one made from the sources. It opens `.aab`, `.apk` and `.ipa` files and folders. The disk image of macOS and the installer of Windows are not opened; the app folder they are packed from is checked. `test/lint/packaged_bundle_check_test.dart` names a job that builds an app and leaves the check out.

### Web builds side by side

Every web build of this workflow lies in a folder named after its commit, `b/<commit>/`: the program with its parts, the assets and the engine; `index.html` and the pages beside the app stay at the root. A Pages deployment reads `builds.json` from the live site, fetches the artifacts of its two newest builds from the runs named there and publishes their folders beside the new one, so a tab that was open before finds the parts of its own build. The new `builds.json` lists each build with its commit, run, time and first-load bytes. An artifact that is gone (after 14 days) is skipped and named in the job summary, and a live site that does not answer means that the new build is published alone. The browser walk keeps the plain layout, and the tools that read a build accept both.

The package of www.deskilo.org has the same folders. Its host lets browsers keep every script and stylesheet for 31 days, whatever the server says, so `tool/web/versioned_entry.mjs` also names those of `index.html` with `?v=<commit>`. The site builder leaves the folder of the newest build before in the package (`--keep`, one by default) and finds it by the package's own `builds.json`, which lists commit and time. `FILES.txt` lists every served file with its SHA-256 and size; `BUILD.txt` names the digest of that list, and the job summary repeats it.

Before a build is published, `tool/web/demo_smoke.mjs` opens the Demo in it: every business with each of its people (`tool/web/demo_links.json`), at the width of a phone and of a computer. It also keeps one tab open while its server changes to the site after a publication, and opens the help there. An error of the page, a failed request, a refused load or a page that does not come within 60 seconds stops the publication.

#### What a browser fetches, and when

- **The first download** holds the start, the sign-in and English. `lib/main.dart` reaches the rest of the app only through `lib/app/whole_app_gate.dart`, which fetches it as a part of its own behind the sign-in; the in-app help, the task recorder, the Demo and every other language are parts of their own. `test/app/front_door_test.dart` reads the imports and names the way by which a page would come back into the first download.
- **Whoever is signed in, or opens a page for everybody, waits for the whole app**, in the same page of the browser. It is not smaller than before; it only no longer stands before the sign-in.
- **The page counts what arrives** (`web/boot_status.js`): it shows the share, says after 20 seconds without a byte that the start failed, and goes on from the last whole piece when somebody presses **Try again**. For that `tool/web/versioned_build.mjs` lays every file of the program above 1 MB down in packed pieces beside it (`<file>.pieces/`), adds the digest of each such file to the content policy of `index.html`, and writes the sizes and the names of the app's files into `flutter_bootstrap.js`.
- `tool/web/slow_start_probe.mjs` opens the build on a line of 1.5 Mbit/s, on one that breaks and comes back, on one that stays broken, before and behind the sign-in, and with a program that is missing or ends with an error. `tool/web/first_load_trace.mjs` measures the first download and what follows it; the ceilings stand in `tool/web/size_budget.json`.

### Credentials and permissions

Validation should be understood separately from delivery configuration. The workflow files state the exact secret names and conditions; values never belong in documentation or logs.

| Operation | Credential/configuration families |
| --- | --- |
| Quality database replay / dictionary refresh / browser walk | Workflow token with `packages: read` for GHCR, plus Docker on the runner; no hosted-project credentials needed for replay |
| Edge deploy / live instance doctor | `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF` or the doctor's explicit project-ref input |
| Edge function drift | `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DEV_PROJECT_REF` and the repository variable `EDGE_DRIFT_EXPECTED_REF` (the same dev ref) |
| Android release | `ANDROID_KEYSTORE_BASE64`, keystore/key passwords and alias; `PLAY_STORE_SERVICE_ACCOUNT_JSON` for actual Play delivery |
| Apple builds and testers | `APP_STORE_CONNECT_API_*`; signing builds additionally use `MATCH_DEPLOY_KEY` and `MATCH_PASSWORD`; external beta distribution can need `BETA_*` contact/demo settings |
| Windows signing | `WINDOWS_CERT_PFX_BASE64`, `WINDOWS_CERT_PASSWORD` |
| F-Droid publishing | `FDROID_KEYSTORE_BASE64`, `FDROID_KEYSTORE_PASSWORD`, and expected certificate input |
| Release failure email | `SMTP_*`, `NOTIFY_EMAIL_TO`; the issue/report remains the other notification channel |

All workflows declare default permissions; validation defaults to `contents: read`. Dictionary refresh grants repository/PR/action writes only to its refresh job; Pages requires `pages: write` and OIDC; release and hosting jobs retain their scoped writes. Third-party actions are pinned by full commit SHA, with grouped weekly Dependabot updates for minor and patch versions; a major version of an action is never proposed, it is read and pinned by hand. Workflow inputs reach shell scripts through environment variables. Windows PR builds never load the signing certificate, and certificate/keystore cleanup runs even after failure. The public doctor's summary contains only public stdout; stderr stays in the runner log.

Concurrency groups normally cancel only a superseded **pull-request** run. Scheduled, dispatched, and release operations generally queue rather than being interrupted midway. Some utilities have no explicit concurrency group; check their YAML before assuming serialization.

## Artifacts and evidence

For quality artifacts, `N` below means the **current `github.run_attempt`**. Always compare the candidate SHA, run ID, and attempt before combining evidence.

| Artifact | Contents / use | Explicit retention |
| --- | --- | --- |
| `quality-classification-attempt-N` | Database, topology and web verdicts, reasons, classifier version | Workflow/action default unless specified |
| `testshard-{gate,money,workspace,rest}-attempt-N` | `envelope.json`, `tests.jsonl`, `lcov.info`; exact evidence consumed by the aggregate | 14 days |
| `browser-walk-result-{first,again}-<journey>` | The end of one attempt as data, for the summary | 14 days |
| `browser-walk-traces-{first,again}-<journey>` | Only of a journey that failed: Playwright traces, pictures, server calls, the words of each page, the measured forms | 14 days |
| `quality-code-attempt-N` | Test discipline rows and coverage result rows | Repository default |
| `quality-database-attempt-N` | Database rows and diagnostic reports emitted under `report/` | Repository default |
| `quality-report-attempt-N` | Rendered final quality report | Repository default |
| `quality-timings-attempt-N` | Test timings and bounded event identities/times, without printed/error text | 14 days |
| `test-inventory-attempt-N` | Generated testing inventory, on the quality schedule only | Repository default |
| `launch-logcat` | Full captured Android launch/background/resume log | 7 days |
| `einvoice-validation`, `saft-samples`, `vat-filing-samples` | Generated samples and, for e-invoices, validator reports/summary | Repository default |
| `perf-journeys` | `report/perf.psv`, including declared measurement limits | 30 days |
| `source-identity-<leg>` | Exact release source and build-profile identity | 90 days |
| Platform/site artifacts | AAB, DMG, MSI, web directory, site ZIP, or debug APK as named by the workflow | Varies; see YAML |

The run summary is the fastest starting point, but a missing artifact, truncated test stream, or failed producer cannot be repaired by a reassuring summary. The final quality gate checks producers and their evidence as well as row text.

## Diagnosing and retrying a failed run

1. Check the run's **event, source SHA, and attempt**, then the quality table and failed step. A PR run can use GitHub's candidate merge SHA; do not substitute another branch's result.
2. Find the first useful producer failure: analyzer/codegen, the failing test or pgTAP assertion, stack startup, a contract diff, or an artifact validation error. The final report often fails because that producer failed.
3. Fix deterministic defects in code or generated outputs and push a new candidate. Read sibling database steps even if migration replay or a sequence check already failed.
4. For a genuinely transient failure on an **unchanged** quality candidate, rerun the **whole workflow once**. Do not use failed-job-only or individual-job reruns: the aggregate requires all four shard envelopes, the plan, and row artifacts to belong to the same run attempt. It will not borrow earlier-attempt successes.
5. A rerun of an old run uses its old source/workflow. Changed workflow code needs a new normal run. Verify current-head checks after pushing; an earlier green run does not validate the new head.

Common failure signatures:

| Symptom | Pragmatic next step |
| --- | --- |
| Localization or generated-code drift | Run the named generators with the pinned toolchain, inspect the diff, and commit the generated output with the change |
| Analyzer info treated as fatal | Correct the reported source issue; the command is intentionally `dart analyze --fatal-infos` |
| Missing/mismatched shard or attempt | Inspect all four current-attempt artifacts and producer outcomes; whole-workflow rerun only if transient and unchanged |
| Shard hits its timeout | Find its last test/timing evidence and reproduce the affected test; increasing the cap alone does not fix a stuck or slow test |
| "User-defined transformation of asset assets/instance/bundle.json failed" | Read the sentence under `stderr:`; it names the folder, the migration number or the command that puts the small file back |
| Coverage absent or malformed | Repair the producer/merge evidence before interpreting percentages; do not lower the floor |
| GHCR login or image pull failure | Inspect job `packages: read`, registry login, and actual image registry; distinguish infrastructure failure from migration SQL failure |
| Contract/catalogue mismatch | Reconcile the merged migrations and operations, regenerate the applicable contract/bundle/catalogue outputs, and verify the resulting candidate |
| pgTAP permission or isolation failure | Read the assertion and role transition; reproduce against a disposable database with the correct grants and transactional fixtures |
| Android launch crash | Download `launch-logcat`, inspect `AndroidRuntime`/fatal exceptions and the release build's resource or shrinker behavior |
| XML/schema rejection | Inspect the generated sample, validator rule, pinned schema, and writer; retain the sample that reproduces the defect |
| Green build but no deployment/upload | Read summary and selected inputs for skipped credentials, `deploy=false`, unsigned packaging, or an artifact-only build |
| Green doctor run with an unhealthy instance | Read its findings issue and summary; health findings and inability to execute are distinct outcomes |

Read-only CLI examples, followed by the supported unchanged-candidate recovery:

```sh
gh run list --repo fdittgen-png/deskilo --workflow quality.yml --limit 10
gh run view RUN_ID --repo fdittgen-png/deskilo
gh run view RUN_ID --repo fdittgen-png/deskilo --log-failed
gh run download RUN_ID --repo fdittgen-png/deskilo \
  --name quality-report-attempt-N --dir /tmp/deskilo-quality-report

# Only for a transient failure on an unchanged quality candidate:
gh run rerun RUN_ID --repo fdittgen-png/deskilo
```

Manual validation dispatches can target an existing branch without publishing an app:

```sh
gh workflow run quality.yml --repo fdittgen-png/deskilo --ref BRANCH
gh workflow run android-boot.yml --repo fdittgen-png/deskilo --ref BRANCH
gh workflow run edge-functions.yml --repo fdittgen-png/deskilo \
  --ref BRANCH -f function=all -f deploy=false
gh workflow run web.yml --repo fdittgen-png/deskilo \
  --ref BRANCH -f ref=BRANCH -f deploy=false
```

### A test that is red only on another day

Two runs ask what will be red later. They look at different days, so one does not replace the other.

| | The night | A batch |
| --- | --- | --- |
| Run | `CI · Quality report`, 04:30 UTC, on `master` | `Tools · Database preview` on a branch `lane/day-rN` with the batch's files, started by `day_batch.sh` |
| The day its tests believe in | 14 days later, 23:20 UTC | 45 days later, 23:20 UTC |
| Tests | The app's tests and the database tests; the database tests on today's date as well | The database tests |
| When the answer comes | In the morning, for what is on `master` already | After 6 to 13 minutes. Nothing waits for it, so it can come after the merge |
| Who sees a red | Whoever opens the run; it is written into the open issue about the night's reds | The Lead: `DAYS RED batch N on DAY (run ID)` and the failing tests stand in `walk_batch.log` on the development machine, and the script that waits for events passes the line on. The test is repaired in the batch that is open then |

What to write down, so that the same red can be had again a week later:

1. **The day.** The night says it in the summary of the run ("The tests of this run believed it was ..."). A batch says it in its line, and in the log of the step that runs the tests.
2. **The commit.** `gh run view RUN_ID --json headSha,url`. The branch `lane/day-rN` is deleted after the run; its commit holds the same files as the batch's own.
3. **The tests.** `python3 tool/factory/lane/red.py RUN_ID` prints each failing test with its message and the address of the job.

The same day again, on any commit and at any later time:

```sh
git push origin COMMIT:refs/heads/lane/day-again
gh workflow run db-preview.yml --repo fdittgen-png/deskilo \
  --ref lane/day-again -f day="2027-02-14 23:20"
# The app's tests too, as the night runs them:
gh workflow run quality.yml --repo fdittgen-png/deskilo \
  --ref lane/day-again -f day="2027-01-14 23:20"
git push origin --delete lane/day-again   # when the run is over
```

The repair is in the test, never in the limit or the day: it takes its days from the day the business has (`workspace_today`), not from the calendar or from UTC. `db.py NUMBER --hours` tries one file at every hour of the next day, on six days after it, at the turn of the month, also in its first minutes, and in the nights the clock changes.

## Local preparation and maintenance

Use the repository's pinned Flutter version and an isolated branch. On the shared development machine these commands, kept in [`tool/factory`](https://github.com/fdittgen-png/deskilo/tree/master/tool/factory), run from the branch's worktree:

| When | Command | What it does | Takes |
| --- | --- | --- | --- |
| While working | `guarded-flutter-test.sh` with up to five touched test files, `tests.sh` with more files or a folder | Runs only those tests; `tests.sh` bundles them into a few processes, and a file that fails in a bundle is judged by a run of its own | seconds to minutes |
| While writing a migration or a pgTAP file | `db.py 961 341` | Replays the migrations on a database of the machine's own, writes the contract, the policy list and the function snapshots into the worktree, and runs the pgTAP files with these numbers. Without numbers it runs the whole suite | 10 to 40 seconds; the suite 2 to 5 minutes |
| Done, with a migration or more than 500 picked test files | `check.sh` | Writes the snapshots and rebuilds stale generated files, then runs the source rules and the analyzer; a red one ends the check there. After them the rest of `test/lint` and `test/i18n`, the changed tests and those that read a changed tool, the whole pgTAP suite, the secret scan and the suites of touched packages, all to their end. It names the journeys of the browser walk that need a run in CI. When the machine's long test slot is taken, or the list is longer than 450 files, the analyzer and the tests run as a lint preview instead, and the command names that run | 6 to 9 minutes, 3 to 5 when a rule is red, or 2 here and then the run |
| Done, any other branch | `preview.sh` | Rebuilds stale generated files and runs the source rules and the tests that hold a list the change belongs in (routes, migrations, policies, provider hashes), then starts one lint preview with the tests of the touched areas; a red rule stops it. When the change takes away or moves a word that a journey of the browser walk taps or reads, that journey is walked beside the preview and is part of the answer (`BROWSER-WALK`). After a green preview of the same branch, a small addition is proved here with the analyzer and the changed tests, and the answer names the green run (`PROVED HERE`); such an item always gets a merge run | about 2 minutes here, then the run |

A red answer names everything it found: fix all of it, then ask once more. Without these commands, start with `dart run tool/preflight.dart --list`; run only the generators it selects, inspect their output, and run fatal-info analysis plus lint and affected tests. The complete suite belongs in CI.

The test guard lets one long and two short runs work at a time, ends a run that grows past its memory limits, and refuses more than 40 separately started files. A run of up to five files takes the short slot, and goes to the head of the line when that slot has no room. `tests.sh` puts about forty files into a bundle; a run the guard has stopped starts once more in smaller bundles and never file by file.

`db.py` needs no container and no network. It runs [PGlite](https://pglite.dev), Postgres 17 compiled to WebAssembly, with stand-ins for what the hosted platform provides before the first migration (`tool/factory/lane/pg`). All migrations replay in about 20 seconds; the result is kept per state of `supabase/migrations`, so the next question costs a copy. It has one connection: an assertion about locks and every two-session script stay with CI, as does the check of the writes tried on posted documents.

One test file may take ten minutes in `db.py`; a longer one is stopped, the run says so and keeps the list of files that ran before it. One statement may keep 4 GB of temporary files on disk (`DB_TEMP_LIMIT`); one that needs more is red, with its file, its line and its text. `merge_int.sh` takes the newest integration branch into an item. When both sides only added sentences at the end of the store's release text, it keeps the sentences of both (`notes_join.py`); any other conflict there is left to a person. When an item changes a server function, `check.sh` and `preview.sh` also run the check that every catch says what happened.

For database changes, prove the actual RLS/RPC/trigger behavior with pgTAP or the relevant real-database harness. A mocked adapter does not prove a database authorization rule. Live-project health inspection and deployments are separate from ephemeral CI verification.

Measure performance from comparable run samples: queue time, executing job time, setup overhead, and the slowest parallel shard. Do not sum parallel wall clocks or present a proposed shard balance as a measured speedup. [`scripts/ci_timings.sh`](https://github.com/fdittgen-png/deskilo/blob/master/scripts/ci_timings.sh) and the timing artifacts help locate the critical path. [`docs/ci/CI_BASELINE.md`](https://github.com/fdittgen-png/deskilo/blob/master/docs/ci/CI_BASELINE.md) contains dated historical samples; its old layouts and protection snapshots are not current settings evidence.

When changing CI, update its producers, consumers, `needs` graph, artifact names, retry behavior, quality manifest, and workflow tests together. Coordinate job-name changes with their report consumers and any configured protection. Keep this page and its repository source, `docs/wiki/CI-and-Automation.md`, in step when publishing the wiki.

Related documentation: [Implementation](Implementation), [Technical reference](Technical-Reference), [Environments: dev and prod](https://fdittgen-png.github.io/deskilo/guide/en.html#user.advanced.environments), [workflow conventions](https://github.com/fdittgen-png/deskilo/blob/master/.github/workflows/README.md), and [contribution rules](https://github.com/fdittgen-png/deskilo/blob/master/CONTRIBUTING.md).

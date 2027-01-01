# Agent rules (binding — humans and AI assistants)

These rules are version-controlled so a fresh clone sees them. They mirror the sibling project tankstellen/Sparkilo.

**Project skills** (`.claude/skills/`, indexed in `CLAUDE.md`) carry the how-to behind each rule: `deskilo-ship-feature`, `deskilo-supabase-migration`, `deskilo-widget-test-gotchas`, `deskilo-reports`, `deskilo-documentation`, and the project-agnostic `project-evolution-playbook`. A rule lives here once; a skill points to it instead of restating it.

## What you change, what to read

Read the first row and the row of your change, not the whole file.

| What you change | Read |
|---|---|
| Any branch | [HARD RULES](#hard-rules) · [Coding rules](#coding-rules) · [Testing rules](#testing-rules) · [Before a push: the fast gates; the full suite runs in CI](#before-a-push-the-fast-gates-the-full-suite-runs-in-ci-1447-2121) · [Decide, commit, never park](#decide-commit-never-park-owner-2026-10-25) |
| A feature flag | [Feature management (lifetime rule, #502)](#feature-management-lifetime-rule-502) · [One feature branch at a time — the registries are append-at-one-spot](#one-feature-branch-at-a-time--the-registries-are-append-at-one-spot) · [The Features screen's process overview has no feature flag](#the-features-screens-process-overview-has-no-feature-flag-1327) · [The development mark has no feature flag](#the-development-mark-has-no-feature-flag-917) |
| A migration, function or policy | [Every migration ends with its version](#every-migration-ends-with-its-version-1312--no-exceptions) · [System columns on every table](#system-columns-on-every-table-992--no-exceptions) · [A grant row never proves access](#a-grant-row-never-proves-access-1120) · [Generated files must merge cleanly](#generated-files-must-merge-cleanly-2121) |
| A form or an input | [A form asks only for what the app cannot know](#a-form-asks-only-for-what-the-app-cannot-know-5484) · [The configurator — every parameter has its point](#the-configurator--every-parameter-has-its-point-4792) · [Every parameter carries a help symbol](#every-parameter-carries-a-help-symbol-763) · [Data integrity: a read, an edit and a failure mean one thing each](#data-integrity-a-read-an-edit-and-a-failure-mean-one-thing-each-4489) · [The identity form is ONE form](#the-identity-form-is-one-form-886887) |
| A printed document | [Printed reports: the window-envelope contract](#printed-reports-the-window-envelope-contract-873874--no-exceptions) · [US Letter has its own convention](#us-letter-has-its-own-convention-3981) · [The edges belong to the design](#the-edges-belong-to-the-design-902) · [Positioned report layouts — the CLI is the tester](#positioned-report-layouts-875--the-cli-is-the-tester) |
| A page or a route | [A form asks only for what the app cannot know](#a-form-asks-only-for-what-the-app-cannot-know-5484) · [Feature management (lifetime rule, #502)](#feature-management-lifetime-rule-502) · [The trailing chevron means one thing](#the-trailing-chevron-means-one-thing-1182) · [Every parameter carries a help symbol](#every-parameter-carries-a-help-symbol-763) |
| A configurable value | [No hardcoded values — every configurable value has a UI point](#no-hardcoded-values--every-configurable-value-has-a-ui-point-2476) · [The configurator — every parameter has its point](#the-configurator--every-parameter-has-its-point-4792) · [Every parameter carries a help symbol](#every-parameter-carries-a-help-symbol-763) |
| A permission or a validation domain | [Validation domains grow in FOUR places](#validation-domains-grow-in-four-places-767769) · [A grant row never proves access](#a-grant-row-never-proves-access-1120) · [One feature branch at a time — the registries are append-at-one-spot](#one-feature-branch-at-a-time--the-registries-are-append-at-one-spot) |
| Master data | [Master data lives on the Master data page](#master-data-lives-on-the-master-data-page-4485) · [No hardcoded values — every configurable value has a UI point](#no-hardcoded-values--every-configurable-value-has-a-ui-point-2476) |
| Help, guides, pictures | [Every parameter carries a help symbol](#every-parameter-carries-a-help-symbol-763) · [Guides & illustrations](#guides--illustrations-765) · [Never write a count of this repository down](#never-write-a-count-of-this-repository-down-1334) |
| A read of money or of stored data | [Data integrity: a read, an edit and a failure mean one thing each](#data-integrity-a-read-an-edit-and-a-failure-mean-one-thing-each-4489) · [A grant row never proves access](#a-grant-row-never-proves-access-1120) · [Coding rules](#coding-rules) |
| A cache or anything kept on the device | [The cache belongs to one person on one server](#the-cache-belongs-to-one-person-on-one-server-1124) · [Data integrity: a read, an edit and a failure mean one thing each](#data-integrity-a-read-an-edit-and-a-failure-mean-one-thing-each-4489) |
| The look of navigation: lists, rows, chevrons | [The trailing chevron means one thing](#the-trailing-chevron-means-one-thing-1182) · [Code health: measure, never regress](#code-health-measure-never-regress-2491) |
| Joining, conversations, servers, houses | [Joining by invitation has no feature flag](#joining-by-invitation-has-no-feature-flag-1652) · [A person's own conversations have no feature flag; a space's do](#a-persons-own-conversations-have-no-feature-flag-a-spaces-do-1824) · [Connecting another server with your identity has no feature flag](#connecting-another-server-with-your-identity-has-no-feature-flag-1834) · [Seeing an organisation's houses has no feature flag; managing one does](#seeing-an-organisations-houses-has-no-feature-flag-managing-one-does-4006) |
| An assistant tool | [Agent tooling (MCP)](#agent-tooling-mcp) · [Data integrity: a read, an edit and a failure mean one thing each](#data-integrity-a-read-an-edit-and-a-failure-mean-one-thing-each-4489) |
| A call to another server, an e-mail or a push | [Ways out of DesKilo](domain/WAYS_OUT.md): the row to write or to correct · [Coding rules](#coding-rules) |
| Before a merge or a closure | [Before a merge: evidence, not claims](#before-a-merge-evidence-not-claims-3717) · [Ready, Done and closure](#ready-done-and-closure) · [Git rules](#git-rules) |

## HARD RULES

0. **No work stays unpushed (owner, 24 Nov 2026 — repeated, never to be ignored again).** Commit after every coherent step and push your branch after every few commits (at most 30 minutes of work, and always before you stop, hand off, wait or run a long suite). A branch with no PR starts no CI, so a push costs nothing. Twice a restart nearly destroyed hours of unpushed work (23 Nov: #4367 app half, #4184, #4185, #4162, #3732 and more lived only in local worktrees). A machine job (`~/.claude/hooks/rescue-push.sh`, every 10 minutes) pushes committed work and snapshots uncommitted work to `rescue/<branch>`; it is the safety net, not the rule: a READY whose branch was saved by the net instead of by its owner is a process failure the lead records.
1. **No hard-coded user-facing text.** Every string goes through ARB / `AppLocalizations`, read as `context.l10n.key` — never null: without delegates it reads the English ARB, so there is no Dart-side English fallback (#2388; `test/lint/no_nullable_l10n_test.dart`). English (`en`) is the canonical locale — every key must exist there. FR, DE, ES and IT are maintained launch locales: every new key needs all five translations in the same PR. Enforced by a lint test with a ratchet-to-zero baseline.
2. **Never develop without a GitHub issue.** Work larger than one PR is split into finite checkpoints that are already stated in the issue (or its approved breakdown); do not run a recursive decomposition pass. See [Ready, Done and closure](#ready-done-and-closure).
3. **Clean codegen before push.** After touching any freezed class or `@riverpod` annotation: `dart run build_runner build --delete-conflicting-outputs` from clean; commit the generated files; zero drift on push. On the shared machine `regen.sh` writes the hash of a provider whose body alone changed and names the providers that need the generator.
4. **Locale key parity.** The key-parity test fails CI if any locale is missing keys vs. `app_en.arb`.
5. **Every parameter has its point in the configurator.** A configurable parameter is not finished until the app's configurator reaches it — its settings screen and the setup step that opens that screen — in the SAME PR. Gated by `test/lint/setup_step_coverage_test.dart`; see the section below.

## Coding rules

- No `print` — use `debugPrint`. No `catch (_) {}`. Every `catch (e)` is `catch (e, st)` with the stack trace logged or carried on (`Error.throwWithStackTrace`); there is no `// ignore: catch_no_st`. A bool parameter is named (`{required bool x}`); there is no `// ignore: avoid_positional_boolean_parameters`.
- No inline `BorderRadius.circular(n)` — use `AppRadius` tokens.
- No `setState` for shared state — Riverpod providers only; `@riverpod` codegen, no manual `Provider`/`StateProvider`.
- `presentation/` never imports `data/` — go through `providers/`. `domain/` is pure Dart.
- After `await` in widget code: `if (!context.mounted) return;`.
- No magic strings/numbers in business logic. A constant that is not a choice (arithmetic, a standard's fixed code, a UI size) lives in a constants class with a pinning test; a business value follows "No hardcoded values" below.
- Dates, numbers, currency: locale-aware formatting only (`intl`), never raw string formatting. Currency follows the workspace country.
- All timestamps stored UTC; recurring series recur in workspace-local time.
- No third-party tracking, no GPL dependencies (ADR 0009). FCM is the push transport (ADR 0011).
- A comment states the invariant the code keeps, not the ticket that asked for it: the issue number goes in the commit message, where blame finds it. A reader should learn what a condition means without opening the tracker. New code follows this from the merge of this rule; existing comments are not swept.
- A public top-level declaration in `lib/` has a reader outside its file; otherwise it is `_private`, or `@visibleForTesting` when tests read it (`test/lint/public_surface_test.dart`, #2384). Nothing in `lib/` is dead or read only by tests (`test/lint/dead_code_test.dart`, #2383), and every file of `lib/` is reached from `lib/main.dart` or named with who reads it (`test/lint/unreached_files_test.dart`, #5161). `dart run tool/dead_code.dart [--surface|--reach]` lists the findings.
- A lint test that walks `lib/` walks the packages too (`appAndPackageFiles` in `test/lint/lint_sources.dart`, or `packageLibRoots` in `tool/lib_roots.dart`), or stands in the list of `test/lint/rules_read_packages_test.dart` with the reason why no package can have what it looks for. A package in `pubspec.yaml` is imported, or named with what runs it (`test/lint/declared_packages_test.dart`, #5858).

## No hardcoded values — every configurable value has a UI point (#2476)

A **business value** is never written in code: a rate, an amount, a
threshold, a limit, a date, a country or currency list, a text a law or a
contract dictates, a tax or account code, a default an owner might want
otherwise. It is **configuration or reference data**, stored with its source
and validity (a change is a new version, never an edit), delivered to the app
and to the SQL functions from ONE place — never a Dart constant and a SQL
copy of the same value.

**Every configurable value has a UI point**: a screen where the person who is
responsible for it changes it, with the permission that person holds, a
readable history and five locales. A value with no UI point is not
configurable, whatever the table says — the PR that adds the value adds its
editor, or states in the issue which existing screen carries it.

What stays in code is what is not a choice: arithmetic and rounding, the
fixed codes of a standard (EN 16931, UNCL5305), the structure of a document,
a layout size. When in doubt, ask whether an owner, an accountant or a
platform administrator could legitimately need to change it without a
release; if so it is data.

**How a business value that is not VAT becomes a setting (#2484).** Add one
entry to `tool/settings/seed.dart` (key, type, default, bounds, unit, group,
scopes, edit permission, floor, `editable: false` for a guardrail that is shown
and not changed), one ARB label in `settings_labels.dart`, and a migration whose
seed block `dart run tool/build_settings_seed.dart --migration ... --since ...`
writes. The editor, the SQL resolver `setting_value(workspace, key)` and the
Dart reader `SettingsSet.read<T>(key)` need nothing else; there is no
`read(key, fallback)`, the registry default is the fallback. Then delete the
literal and its entry in `test/lint/business_literals_test.dart`.

A PR that adds a literal of this kind is reviewed as a defect. **A tax value
is a `tax_reference` row** (ADR 0041): a rate, a threshold, a text, a pattern,
a country list, a form box's groups, an export account or tax code. The VAT
files are pinned by `test/lint/tax_literals_test.dart` at zero outside the
reviewed allow-list `test/lint/tax_literals_allowed.txt` (a standard's code, UI
wording, a capability -- each with its reason); a literal that is not listed
fails, and so does a listed line that moved. The rule applies to every new
feature from now on, not only to VAT.

## Data integrity: a read, an edit and a failure mean one thing each (#4489)

The contract is [`docs/domain/contracts/data-integrity.md`](domain/contracts/data-integrity.md); these are the rules a change obeys.

- **A failed read is never an empty answer.** A read a form needs before it may file something (rates, units, a catalogue) has three outcomes: answered (empty included), still reading, failed. A failure is said with a way to ask again (`ReadFailureBanner`, or the form does not open); it never becomes `const []`, `0`, a default object or "no VAT". `guardRead`'s fallback says the failure; it does not invent the value. `test/lint/failed_read_is_not_empty_test.dart` counts both shapes per area, down only.
- **An edit keeps what it did not touch.** An editor builds what it saves from the record it read (`copyWith` on the loaded value), never from its controls alone: a field the editor does not show, a translation in another language, a rule it has no control for, a retired child, an order — all are saved as read. Removing something is an explicit act of the person, never the result of leaving a control empty that was never filled from the record. Every editor of a record with more fields than controls has a test "a one-field save keeps the rest".
- **A child is edited by its key.** A choice, a label row, a line: its key or id never comes from its text or its position, and is never an input once it exists. Reword, retire, reorder and add are separate acts.
- **A stored reference the current list does not offer is kept.** A picker offers the stored value with the list's, shows it, and saves it unchanged until the person picks another. A list of what the installation supports (operating countries) is not the list of what may be stored (a person's country).
- **A reference is an id or an immutable key, never a label, a percentage or a leaf code.** Two rows with the same label or the same percentage stay two rows; a match by text offers candidates, it never picks the first.
- **A fault is an error in the trace once; an answer is a warning.** `Unreadable` and `Defect` are errors (they may be reported); a refusal the server worded, a lost connection and a held request are not. Catch through `runCommand`, `guardSave`, `guardRead` or `runGuarded`, which apply this; when a failure is thrown again, it is thrown with the stack of its first catch (`Error.throwWithStackTrace(e, st)`, `CommandRefused.stack`).
- **Nothing proves a write did not commit except the server saying so.** A timeout, a lost answer or an answer that could not be read after the request left is unknown, never "refused": the same request id is reconciled (`IssueAttempt`), never a new one.
- **Every door keeps the same rule.** A rule a Dart picker enforces is also the server's (a constraint or the command's own check), and holds through the configurator, an import and a direct call. A picker alone is not a fix.

## Feature management (lifetime rule, #502)

- EVERY user-facing functionality ships behind a `WorkspaceFeature` flag — for the lifetime of this project. A new functionality lands with: the enum value, a `featureManifest` entry (defaultOn/requires), `featureXxx`/`featureXxxDesc` l10n keys ×5, `features.contains(...)` gates on its UI surfaces, its assessment line in `feature_lifecycle.dart` (a new shipped feature starts **beta by owner decision**, `_ownerBeta`, basis `ownerDecision`, never stable; evidence ids move it to basis `evidence`, and only evidence raises it to stable — #2519; `unreviewed` is for a reserved flag nothing consumes) and its row in the generated process catalogue (#1863 retired the count pin: `test/lint/feature_registry_test.dart` now checks completeness, stable keys, tiers and dependencies).
- The Demo's reference is an organisation (#4009): the head Atelier du Marché (`ws-1`), where every feature is on with seeded data and a process a persona can perform, and its houses in London, New York, Zurich, Milan and Leipzig, which the first-run card offers to enter (the Berlin practice stays outside, offered apart). A feature's Demo use case goes into the reference organisation: in the head, or in a house when the feature is tied to that house's country, with the reason in `_elsewhere` of `test/core/demo/demo_scenarios_test.dart`; a scenario in a business outside the organisation (the Berlin practice) fails, and a check reads only the business its scenario names (the list only shrinks; a scenario that only shows its switch is on is a budget that only falls).
- Default ON unless the feature is risky or needs owner setup; dependent features declare `requires` so the Features screen explains the chain.
- OFF must degrade honestly: the entry points disappear (and their routes redirect); already-stored data stays untouched.

- **The server reads the same registry (#1333).** A gate in SQL asks
  `public.feature_effective(workspace, 'key')` — stored JSON boolean over
  the default, AND every parent — never `feature_flags ->> 'key'` by hand.
  `public.feature_registry()` reads the rows of `feature_registry_entries`
  (0949), which come from `featureManifest`: adding, removing or re-parenting
  a feature, or changing its default or tier, means a migration carrying the
  rows `dart run tool/build_feature_registry_sql.dart` prints (a few lines,
  between its markers); the function is never restated.
  The template field registry is rows the same way since 1046:
  `public.template_field_registry()` reads `template_field_entries`, and a
  field the configuration transfer carries is added, changed or removed by a
  migration carrying the rows `dart run tool/build_template_field_registry_sql.dart`
  prints, never by restating the function.
  The tables the workspace export writes whole are rows of `export_tables`
  (1047): a migration that adds one appends its row between the export table
  markers; `export_workspace_records()` is restated only when its logic changes.
  The tables a person's own export reads whole are rows of
  `personal_export_tables` (#4352): a migration that adds a personal table
  appends its row (key, table, person column, scope) between the personal
  export row markers; `export_my_data` is never restated or patched again
  (`test/lint/gdpr_export_coverage_test.dart`).
  `test/lint/feature_registry_sql_test.dart` names the feature until it does.

Every `WorkspaceFeature` also belongs to exactly one primary subprocess in
`workspace_process.dart`, or has an explicit internal classification reason.
Regenerate `docs/design/process-catalogue.md` with
`dart run tool/build_process_catalogue.dart` after changing either registry.

`dart run tool/feature_audit.dart` proves the structure from the code (#2522): dead flags, server gates on
unregistered keys, nested double gates, gates living only in screens another feature's route guard owns (`--json` prints the route map); `test/lint/feature_audit_test.dart` pins them in `docs/design/FEATURE_AUDIT_BASELINE.json` (a finding may only leave; `--baseline` rewrites it, new entries need a reviewed reason).

## Before a push: the fast gates; the full suite runs in CI (#1447, #2121)

On the shared development machine one command runs all of it, bundled, and names every red at
once (`tool/factory/lane`; what each does: the wiki page CI and automation):

- an item with a migration, or one with more than 500 picked test files: `check.sh`, six
  to nine minutes, the whole pgTAP suite included; a red source rule or analyzer ends it after
  three to five. Its merge run repeats everything, so it needs no
  preview, neither lint nor database (`db.py` answers while you write). When the machine's
  long test slot is taken, it sends the tests to CI instead of waiting and names the run;
- every other item: `preview.sh`, one run in CI;
- only the migration's number changed after a green check: `number_only.py OLD_SHA NEW_SHA` says YES
  when nothing else did. Then `db.py N` and `rules.py`, and the READY note names the green run.

Run it once, on the committed work, before READY; not before every push of unfinished work.
While working, run only the touched tests. Anywhere else, run by hand and see green:

```bash
dart analyze --fatal-infos            # exactly what CI runs (flutter analyze misses the riverpod_lint plugin)
flutter test test/lint                # every lint and registry pin
flutter test test/<the folders your change touches>
dart run tool/preflight.dart --list   # which generators AND which tests (the lint folder included) this change implicates; run its printed `flutter test` line on the final head; when that line is too long to run locally, run at least its printed guards line
```

Programme selection (the next outcomes, slots and bounded exceptions) lives only in
[#3542](https://github.com/fdittgen-png/deskilo/issues/3542) and
nowhere else. Read the selected issue, its later
corrections and the current claims; priorities are not copied into source.

The PR's Tests section carries one receipt line:
`candidate/tree | implicated generators + actual exits | analyze/lint/affected tests + exits | generated diff reviewed | NOT RUN/BLOCKED evidence + precise reason`.
A source change after it invalidates its affected evidence.

The local gate is analyze, the lint folder once, and the tests `--list` prints (the table `tool/preflight/test_map.json` plus the importers of each changed file, #3715); the gate follows what CONSUMES a change, not the files edited. Then run ONLY the generators `--list` names (never the whole preflight:
its build_runner step can hang in a worktree). Every generated file has a
drift gate in CI, so a generator forgotten locally costs a full round
trip to learn something the working tree already knew.

**The full suite runs in CI only.** Do not run `flutter test` without a
path before a push: the quality job runs the whole suite on every pull
request, and several local full suites on a shared machine starve each
other into timeouts. Docs-only changes need only the lint/doc tests.

**A folder run goes to a hosted runner (#4015).** On a shared machine three
test runs saturate the processor, and a folder of twenty minutes keeps the
three-file check of somebody else waiting. Locally, run the lint folder and
the test FILES the change wrote or edited. For the folders `--list` names,
push the branch and run them on a hosted runner, before the pull request:

```bash
scripts/branch_check.sh <branch> test/features/workspace test/ux
```

It dispatches `Tools · Branch check`, waits, and prints one total line
(`BRANCH CHECK: ok -- <n> passed, <m> skipped (<k> paths)`) and, for a
failure, each failing path's line with the names of its failed tests. Each
named path runs on a runner of its own (#4044), so name the folders apart
(`test/ux test/a11y`, not their parent) and the wait is that of the slowest
one; at most twelve paths in one run. Work on something else meanwhile; the count goes into the receipt
line like a local one. It gates nothing: the pull request's Quality run stays
the gate.

## Code health: measure, never regress (#2491)

`dart run tool/code_health.dart lib out.json` measures every function
(cognitive and cyclomatic complexity, length, parameters) from the syntax
tree; `--hotspots` joins that with the commits since a date; `--cycles`
lists the features that import each other; `--baseline` rewrites
`docs/design/CODE_HEALTH_BASELINE.json` (limits, budgets and the held
functions only; the totals and the summary are derived with `--summary` and
shown on every CI run, never committed, #3415). A file the parser rejects is a
failure, not a smaller measurement.

`flutter test test/lint` (`code_health_test`, `file_length_test`,
`part_of_test`) holds the result. The baseline names the functions at or
over a limit; each may only stay or fall, a function it does not name must
be under every limit (a rename or an extraction is a new function), and a
function that improves lowers its baseline line in the same pull request:
the failing test prints the line to write. A budget that sits far above its
file, and a new `part of` file, fail the same way.

Every per-file budget (#2598) is one generated block, `budgets`, of
`docs/design/CODE_HEALTH_BASELINE.json`: file length, `setState` per
library, repositories in widgets per feature, imports per feature pair and
the `part of` count, and the scanned literals `workspaceGenericError`,
raw `fontSize:` / `Color(0x` / `fontWeight:`, raw spinners and help-card
mounts. `dart run tool/code_health.dart --baseline` rewrites
all of them; it lowers a number and refuses (exit 1, nothing written) to
raise one. An entry that has to exist anyway is written once with
`--allow-new=<category>:<key>`, and its reason is one line in
`docs/design/CODE_HEALTH_BUDGET_REASONS.txt`
(`<category> <key> // #issue reason`, no number, no change log). A failing
test prints the command, never a line to write by hand. No per-file map is
left in a lint test. Do not run the whole
measurement as a separate pre-push step; the lint run already does.

## Generated files must merge cleanly (#2121)

A committed generated file is rewritten by every pull request that moves
its source, so its LAYOUT decides whether two open pull requests
conflict — and every conflict costs a merge of master, a regeneration and
a new CI run. A generator that writes a committed file therefore:

- writes one line (or one block) per entry, sorted by the entry's name —
  never in contribution order, which makes every addition append at the
  same spot;
- writes no totals, counters, per-entry volumes or content hashes that
  move with unrelated edits; the tool prints them, the checker computes
  them;
- keeps entries off adjacent lines where a single entry is one line
  (git conflicts on adjacent lines too);
- or is not committed at all when nothing reads it from the tree — the
  test inventory is generated by `dart run tool/test_inventory.dart` and
  published by CI.

`test/tool/generated_merge_test.dart` merges two fixture contributions to
each converted file with `git merge-file`, beside the old layout as a
negative control. Migration aggregates (`APPLIED.sha256`, the bundle,
`contract.txt`, `policies.txt`, `grants.txt`, `requiredSchemaVersion`) still conflict
between two migration pull requests, on purpose: that conflict is the
signal that the later one must take the next number.

## Testing rules

- An evidence document (`docs/testing/*EVIDENCE*.md`, pilot checklists, issue comments) names roles, never people: "the pilot operator", "the owner". The operator rows of #1285 and #1974 follow it (#2605).
- TDD pyramid 70/20/10 — the target, never a claim about the suite as it is; `dart run tool/test_inventory.dart` prints that (#1334). Bug fixes: write the failing test FIRST, calling the exact method the failing UI calls.
- Twin-bug audit before closing: grep for the same anti-pattern elsewhere; fix all occurrences in one PR.
- Producer + consumer ship together — never merge the reader half of a feature without the writer.
- If a fix adds an affordance (button, banner), a test must tap it.
- Structural widget tests only — no platform-baselined golden PNGs.
- Fakes over mocks: a callback is a closure that notes what it was called with; no mocking package is installed.
- **Every nested surface is reached, excluded or held as debt (#5219, UX-01).** A task, sheet, dialog, choice menu or
  picker opened over a page is found in the syntax tree of lib (`tool/nested_surfaces/scan.dart`); a test reaches it by
  naming the widget it builds or the public function that opens it. The rest is debt in
  `docs/testing/nested_surfaces/<module>.json`, which never grows: a new surface gets a test or an exclusion with its
  reason. `dart run tool/nested_surfaces.dart` lowers the ledger and carries a moved surface's debt; it refuses to raise
  it. `acceptance.json` traces each audit finding to its source and the proof that closes it.
- **A claim about the DATABASE is proved in the database (#1226).** RLS,
  a definer function's guard, a trigger, an idempotency check: none of
  them can be tested by a Dart fake, and a lint that greps the migration
  text proves the words were typed, not that they hold. Add a pgTAP file
  under `supabase/tests/database/`; `CI · Database` replays every
  migration onto an empty Postgres and runs them.
  - **`set local role authenticated` or the test proves nothing.** As
    `postgres`, every policy is bypassed. Setting `request.jwt.claims`
    alone makes `auth.uid()` answer while RLS stays off, so the
    assertions pass on a database with no policies at all.
  - **Assert the positive case beside the negative one.** "A sees none of
    B's invoices" is also true when the seed inserted no invoices.
  - **A test holds on any day of the year.** It takes its days from the day it
    runs on, never from a fixed date, and does not count on tomorrow being open
    or in the same month. The nightly run believes it is two weeks later;
    `gh workflow run db-preview.yml -f day="2027-01-01 08:30"` tries any day.
  - **An UPDATE refused by RLS does not raise** — it matches no rows. Read
    the row back with `reset role` and assert it is unchanged.
- **Every test file is classified (#1334).** `dart run tool/test_inventory.dart`
  writes `docs/testing/TEST_INVENTORY.md`, which is generated and never
  committed (#2121: CI publishes it with the quality report);
  `test_inventory_test` holds the classification rules.
  State the file's invariant in its header paragraph. Wait for real I/O
  with `untilReal` (`test/helpers/real_async.dart`), never a fixed delay.
  A file whose widget structure IS the contract says so with a
  `// test-inventory: structure is the invariant — <reason>` comment.

## Never write a count of this repository down (#1334)

`docs/PROJECT_OVERVIEW.md`, `CONTRIBUTING.md`, `docs/wiki/Implementation.md`
and this file may not state how many migrations, feature flags, ARB keys,
tests, routes or workflows exist. Every such number was correct when it
was typed and wrong within weeks — the overview's migration and feature
counts were off by a factor of three, and §D of that document records the
same numbers being corrected by hand once already, in August, before they
rotted again (#1334).

Name the command and let it answer:

```bash
dart run tool/project_scale.dart     # the repository's size, row by row
dart run tool/test_inventory.dart    # the suite, by layer and by action
```

`no_frozen_counts_test` enforces it. A section that records what was true
on a given day keeps its numbers by saying so in its heading —
`<!-- dated: YYYY-MM-DD — why -->` — because history is allowed to be
dated; a claim about today is not.

## Ready, Done and closure

The one shared reference for issues, PRs and agents (canonical wording and the current execution directive live in [#3542](https://github.com/fdittgen-png/deskilo/issues/3542); this section is its checked-in summary, not a second policy).

**Ready** — a checkpoint states the affected user and outcome, current vs expected behaviour, a minimal proving scenario, the exact producer prerequisite (or none), non-goals, business risk, the real consumer, the test layers that apply, and an ownership/size boundary. Refresh `master` and read the body plus later owner corrections first; a missing current proof means `unverified`, not `unimplemented`.

Before implementation, cite the affected invariant row or contract and its delta, or explain why it is unchanged. The [domain-contract convention](domain/contracts/README.md) keeps simple rules in invariant rows and complex lifecycles in pages, maintained by the checkpoint's existing owner.

**Done** — the producer and its real consumer work through success, refusal and recovery paths; acceptance maps to named tests; migration, setup, help, locale and registry changes of the slice are complete; the candidate SHA has green required checks. Operator, device or provider proof that is still missing is `NOT RUN` / `BLOCKED`, never `PASS`.

**STOP** when Ready's outcome is Done. No speculative abstractions, extra platforms, unrelated cleanup or repeated polish cycles. An unrelated defect found on the way is filed separately; a regression the slice caused is fixed inside it.

**Status words:** `still-open/unverified`, `implemented-in-PR #N`, `verified-at-SHA`, `blocked-by <checkpoint>`, `released-in`. Implemented is not verified, verified is not released.

**Closure rules (in force):**
- Merge only after the required CI checks for the exact candidate head SHA have completed successfully. A queued/running check or a later `master` pass is not pre-merge evidence.
- A partial PR says `Refs #NN`. `Closes #NN` is for the PR that meets the whole acceptance, and the issue is only treated as closed once that PR is merged on `master` with any required release/device/operator evidence recorded.
- A queued auto-merge is not a merge; a changed head SHA invalidates earlier evidence.
- One registry-touching branch at a time (see below).
- A migration takes the number master's latest plus one at push time, and is applied to the dev project before the first push. If master gained a migration meanwhile, merge master into the branch once (never rebase) and the LATER pull request renames its migration to the next free number.
- No tool or AI mentions in issues, commits, PR bodies or any other artifact.
- Repeating the same failing test or conflict after only a new head SHA is a stop signal: record it and change the approach once, with evidence, instead of looping.

**Glossary:** *Checkpoint* — a reviewable slice with its own consumer and tests. *Release gate* — evidence required before a capability is switched on. *Installation* — one verified backend identity; *workspace* — a business scope inside it. *Public / participant / management* — API surfaces (anonymous / authenticated / internal); distinct from the social / community / operational data purposes.

## Before a merge: evidence, not claims (#3717)

Five approved pull requests went red on 2026-11-11. The merge step checks, before any watcher is armed and before CI is waited on:

1. **Evidence.** The body carries one line `Gate: analyze ok · lint ok · <n> listed tests ok`; without it no watcher is armed. On the head, `dart run tool/preflight.dart --base origin/master --list` names the generators and the tests the change implicates. The generators leave `git status --porcelain` empty, and the listed tests ran: the author shows the verdict line, or the merger runs them. Companions:
   - a route → `route_outcomes_golden`, `coverage_manifest`, `route_registry`, `recorder_vocabulary_drift`;
   - a string → `test/i18n`, and `test/` searched for the OLD text;
   - a changed default (format, language, clock, currency, zone) → the test helper pins it, or the tests of every screen that renders it run;
   - a new lint → `lint_sources_test`;
   - a tool → `test/tool`;
   - a provider or screen → `test/` searched for its other consumers.
2. **Structure.**
   - The scope (`git diff --shortstat origin/master...<head>`) matches the scope the pull request names.
   - "Contained in" and "stacked on" are written only after `git merge-base --is-ancestor`.
   - No stacked pull requests: every branch is cut from `master`, and at most two pull requests are in CI at once, on disjoint files.
   - Nothing merges on a red base; a fix lands on the red pull request's own branch.
3. **Contract** (a pull request the merger reviews): each acceptance line of the issue is found in the diff, and a derived value comes from the source the issue names.
4. **Watching.** A watcher ends on the FIRST failed job of any kind and reports the failing test names at once. The author has one try at a red; after that the fix belongs to the coordinator.

`scripts/merge_check.sh <pr> [worktree] [--contains <branch>]` prints steps 1–2 and one verdict line.

## Decide, commit, never park (owner, 2026-10-25)

Binding for every session and every agent.

- **Owner-review gates are yours to decide.** An issue may say it waits for the owner's review of an audit, a table, a proposal or a structural list. If you produced it, review it yourself as the top priority: take the decision with a short reason per item, and post it on the issue as "taken on the owner's behalf". Then implement and commit in the same flow. Ask the owner only for:
  - external accounts or credentials;
  - legal or real-money actions;
  - production deploys or releases.
- **Never leave useful work uncommitted.** Code that helps an issue's acceptance is always committed on the issue's branch and pushed through a PR. That includes a stopped agent's partial work, an earlier session's leftovers and a crash.
  - Before you report a worktree as "left alone" or remove it, diff its uncommitted changes against `origin/master`.
  - If they help, commit them and finish them.
  - Remove a worktree only when its diff is already on master or is superseded, and say which.
- **Worktree hygiene.**
  - Cut every worktree from a freshly fetched `origin/master`.
  - Remove it, and its branch, as soon as its PR is MERGED or CLOSED. Judge this by PR state, because squash merges defeat `merge-base`.
  - Keep at most ten worktrees, and more than 10 GB free on the disk.
  - A full disk makes every command fail. Stop the running agents first, then remove merged worktrees, then `git checkout docs/design` in any worktree that was mid-baseline.
- **Before cutting branch N+1 while PR N is open:**
  - if both add a migration, wait;
  - if both add a `WorkspaceFeature`, registry, permission, event or route-class line, wait, or stack deliberately and merge in order;
  - anything else, go.
- **A change is merged only when its checks ran with the newest master in it** (owner, 1 January 2027; every session, on the Mac and in the app). Two pull requests can each be green and break master together.
  - Right before the merge: `git fetch origin master && git merge-base --is-ancestor origin/master HEAD`, with the checked commit as `HEAD`. If that fails, merge master in, run what the change implies, push, and wait for the three required checks on the new commit.
  - `docs/ci/master-ruleset.json` demands the same of GitHub ("branches must be up to date before merging"). An administrator's account may pass over that rule, so a session checks it by itself and never merges past it.
  - Take master in once, when the PR is next to be merged, not after every merge of others: each time costs a whole run. Earlier only when the PR is DIRTY, when both sides have a migration, or when master changed a generated file, a count pin or a registry line that the branch also changes.
  - Batches do it by themselves: `tool/factory/lead/take_master.sh`, called by the autopilot before it merges.
- **Conflict recipe:**
  - For generated paths (l10n outputs, `assets/instance/*`, `docs/design/CODE_HEALTH*`, `*.g.dart`, `APPLIED.sha256`, `contract.txt`), take master's copy, then run only the implicated generator.
  - For hand-written appenders, keep both sides; for a line changed on both sides, choose one, then look for duplicated declarations.
  - Before committing, both `git grep -l '^<<<<<<<'` and `git diff --name-only --diff-filter=U` must be empty. Never `git add -A`.
- **A migration file stays under 110 000 bytes.** The instance installer passes each file as one psql argument, capped at 120 000 bytes. Split a larger change into consecutive migrations before it reaches master.
- **One `WorkspaceFeature` value per line.** The scale tool reads the enum as text, line by line.

## Git rules

- Branch off `master`; conventional commits; one pull request per issue; a large issue in two or three where that helps the review or the run — no line limit (owner, 11 November 2026, #3542); squash-merge; `Refs #NN` for a partial PR, `Closes #NN` only when the whole acceptance is met (see [Ready, Done and closure](#ready-done-and-closure)).
- Forbidden: direct commits to `master`, force-push to `master`, `--no-verify`, amending pushed commits.
- A branch is brought up to date by merging `master` into it, never by resetting it onto `master`: the reset keeps the old tree and silently puts every file master changed back (`tool/stale_base_guard.dart` fails such a pull request, #3688).

## The configurator — every parameter has its point (#4792)

**A change to a configurable parameter is not finished until the app's configurator reaches it,
in the same PR.** Not "soon", not a follow-up issue. Configuration lives only in the app: the
setup guide asks the questions, and each setup step opens the screen that owns its parameters
(the former web questionnaire left the project, #4792).

A parameter change therefore lands as one commit touching all of:

1. the domain class (`BookingPolicies`, the feature registry, …) and its settings screen, with
   a help symbol on the field,
2. the setup step that reaches it (`lib/features/workspace/domain/setup_steps.dart`, its reach
   in `setup_step_reach.dart`), and its level when it is a feature,
3. the five guides + regenerated `assets/help/*.md`.

`test/lint/setup_step_coverage_test.dart` fails the build when a parameter has no step that
reaches it and names the offender; `setup_steps_contract_test.dart` pins the steps the server
reads. What the gate cannot check is prose: when a rule changes meaning, the step's text and
the guide change with it.

The app's own WebMCP tools (`lib/core/webmcp/webmcp_tools.g.dart`, #2504) are generated from `contracts/mcp/operations.json`, like every other MCP rendering; they run through the app's own commands with the in-app confirmation (ADR 0042).

**Backward compatibility is part of the contract.** A questionnaire someone exported last
month must still load. Every "a questionnaire saved before #N reads as…" rule lives in ONE
place, `migrate()`, in the order the rules were made (`gridHours`/`grid-within-hours` →
`walkup_only`, the permissions #2331 added, `payment` → `cash`, an unknown VAT period →
quarterly); it runs on stored answers and on every loaded file, before they are merged ONTO
the defaults, so a file written before a field existed comes back with that field at its
default instead of crashing `render()`. Files from before #2925 (per-section `<setup>`
blocks) are read by the frozen `parseLegacySetup()` — never extended — and pinned by
`tool/setup/fixtures/`.

**Publishing is a separate step.** Merging updates the repo copy; the live page only moves
when the web workflow runs with `deploy=true` (or a production release train). A merged
change that is not deployed leaves the guides describing a page that does not match.

## Agent tooling (MCP)

The repo ships its own MCP configuration so a fresh clone gets the same tools with no
setup: `.mcp.json` declares the servers, `.claude/settings.json` pre-approves them and
carries the permission allow-list. `.claude/settings.local.json` stays git-ignored for
per-machine opt-ins.

**Dart & Flutter server** (`dart_mcp_server`, official, by the Dart/Flutter team).
Installed globally — `dart pub global activate dart_mcp_server` — because it cannot be a
dev dependency here: it needs `cli_util ^0.5.0` and `flutter_launcher_icons` pins
`^0.4.1`. `.mcp.json` runs it via `dart pub global run`.

What it is good for:

- `analyze_files` instead of `flutter analyze` (the gate itself is `dart analyze --fatal-infos`) — structured, and it blocks until analysis
  is actually complete rather than waiting on a notification that may never arrive.
- `lsp` for real analyzer data instead of grep: `hover`, `signatureHelp`,
  `resolveWorkspaceSymbol`. Each call spins up an analysis server (15–35 s), so plain
  `grep` still wins for a quick literal search.
- `pub_dev_search` before adding a dependency; `pub` for pub commands.
- `dtd` + `vm_service` + `widget_inspector` + `hot_reload` / `hot_restart` +
  `get_runtime_errors` when the question is about what a RUNNING app actually does. This
  is the closest thing to looking at the screen, and it needs no browser extension.

**There is no `run_tests` tool.** Earlier versions had one and this file used to recommend
it; upstream removed it (gone from both the pub 1.1.1 build and the SDK-bundled 0.1.4).
Run tests with `flutter test` — and keep the discipline that already cost this project
once: NEVER pipe it. `flutter test > suite.log 2>&1; echo EXIT=$?` — a pipe masks the exit
code, and a background wrapper once reported success over a suite with seven failures.

**Verified 2026-08-27 against `dart_mcp_server` 1.1.1 — 14 tools.** Probe the server
rather than trusting this list or any README: tool sets move between versions, and a doc
written from release notes is wrong within days. The full set is `analyze_files`, `lsp`,
`pub`, `pub_dev_search`, `read_package_uris`, `rip_grep_packages`, `roots`, `dtd`,
`vm_service`, `widget_inspector`, `hot_reload`, `hot_restart`, `get_runtime_errors`,
`flutter_driver_command`. The `dart-flutter-mcp` skill carries a 30-second stdio snippet
that asks the server for its own list.

The pub build needs **Dart ≥ 3.12**; below that, `dart mcp-server` is the only route. The
two differ by exactly ONE tool — the bundled 0.1.4 has the same thirteen minus
`vm_service`.

**A fresh clone needs one command before this works**, because `.mcp.json` runs a globally
activated binary rather than a project dependency:

```bash
dart pub global activate dart_mcp_server
```

Without it the server simply fails to start. That is the price of the `cli_util` conflict
above; a dev dependency would have travelled with the repo, and cannot.

**And the server's PATH is pinned in `.mcp.json`, not left to the shell (#1111).** The
commonest way this server is dead is that it never started:

```
dart (ENOENT): "Executable not found in $PATH: dart"
```

Flutter bundles Dart at `<flutter>/bin/dart`, and a client launched from the Dock or
Spotlight inherits launchd's environment, not your interactive shell's — so exporting the
directory in `~/.zshrc` fixes a terminal launch and nothing else. The `env.PATH` block in
`.mcp.json` makes the server independent of how the client was started, and travels to a
fresh clone. Do both layers: the profile export so `dart` and `flutter` work in your own
shell, the `env` block so the server does not care.

Two things to check BEFORE suspecting your profile, because each points at a fix that is
not needed: `dart pub global list` (activation), and whether the profile's OTHER exports
are on the failing session's PATH (if they are, it ran). Reconnecting never helps — a
server inherits the environment the SESSION was started with, so a restart is required.

The `--exclude-tool dart_format --exclude-tool dart_fix` flags in that file are a **no-op**:
both tools were removed upstream and are absent from 1.1.1's fourteen. They are kept as a
statement of intent should a future build reinstate them; they enforce nothing today.

**Obscura** (`obscura`) is a small headless browser with an MCP server, for looking at the web app without Chrome or
Edge: read, press, type, take a picture. It fetches its pinned release at the first start and needs `node` only. The app
runs in it through `tool/web/obscura/serve.mjs`, not from a deployed address; how, and what stays on Playwright's
Chromium, is in `tool/web/obscura/README.md`. A picture from it is never evidence for a gate.

**Supabase.** The tracked allow-list holds read-only tools only (`list_migrations`,
`list_tables`, `get_advisors`, …). `execute_sql`, `apply_migration` and
`deploy_edge_function` reach the hosted project, so each developer opts in for themselves
in `.claude/settings.local.json`; the allow-list removes a prompt, never a credential.
Project-destructive tools (`pause_project`, `delete_branch`, `reset_branch`,
`create_project`) are explicitly denied.

`execute_sql` is what makes the **rolled-back live-RPC harness** possible: one
`DO $harness$` block, fixtures and `set_config('request.jwt.claims', …)` impersonation at
top level, per-case `begin/exception` subtransactions, and a final
`raise exception 'HARNESS_RESULTS %'` to smuggle the JSON out while aborting everything.
That harness has caught defects no unit test would have — always run it after applying a
migration that changes an RPC.

## A form asks only for what the app cannot know (#5484)

A day of trading through five test businesses cost more typing than the work
itself: "the customer said yes, deliver and invoice it" took four typed fields
and ten presses, although the order already held every answer. These seven
points decide what a form may ask. They hold for every new form and for each
form a change touches; the forms of today are not swept.

1. **Known is filled in.** Price, open quantity, day, place, VAT, unit,
   currency, customer, project: the first source that answers fills the field.
   The person can change it, and the field says where the value comes from when
   that is not obvious ("from the order", "as last time"). Money and VAT come
   from a record or a rule of the business, never from a guess.
2. **One possible answer is no question.** One place, one bank account, one
   site: shown as text, or left out.
3. **The person's words.** A form says what happened, not which record it
   writes: "12 of 46 half-days used", not "12/46". No name of a field, code or
   batch.
4. **One person can do all of it.** A step for a second person exists only
   where a second person can take it.
5. **What comes next is on the page.** A record that waits says for whom and
   since when. A record that can go on has one filled button with the next step.
6. **Unfinished work is kept.** A draft may have gaps; sending, issuing and
   paying check strictly.
7. **Steps that always follow each other are one press.** The documents
   underneath are made as before, each with its own number and its place in the
   history.

Fewer presses never skip a check of the law: issuing an invoice, filing a return
and paying keep their own confirmation. The questions to ask before a form is
built stand in the skill `deskilo-forms`.

## Every parameter carries a help symbol (#763)

Every parameter and entry field carries a small help symbol in the
app's form (`HelpDot` / `HelpDotTitle`, lib/core/help/help_dot.dart,
`/help?topic=` jump, gated by `formHelpHints`). Adding, renaming or
removing a parameter updates its symbol and its guide anchor in the
same PR. Topics are
localized l10n getters pinned to guide headings by
test/core/help/help_hint_test.dart.

## Guides & illustrations (#765)

**The user guide and the setup guide are written as chapters** (`docs/guide/user`, `docs/guide/setup`,
contract in `docs/guide/AUTHORING.md`), one file per chapter and language. `dart run tool/build_user_guide.dart`
assembles the wiki guides from them, `tool/build_guide_site.dart` renders the static site (`web/guide`), and the
in-app help is compiled from the wiki. Their screenshots are taken by `tool/guide_shots/capture.mjs` from a built
web app, in the Demo workspace, **in the language of each guide**, and are named
`<id>[--<part>].<lang>.b<commit>.jpg` (screen, language, build); `docs/wiki/images/_shots.<lang>.json` records the
build, version and date. A screen change is a re-run of the capture, never a hand edit. The wiki copy below applies
to the other guide families (config, admin, env).

The wiki (`docs/wiki/*.md`) is the SOURCE; `dart run tool/build_help.dart`
regenerates `assets/help/` — never edit the help output directly. Layout
rules for images:

- **One topic-sized image beside the paragraph it explains, each with its
  own one-line italic caption.** No rows of 3+ images sharing a caption.
- **Whole-form stitches** live only inside `<details><summary>…</summary>`
  at their wiki section's end; `build_help` strips details blocks, so the
  in-app help never regains giant image blocks.
- **Every heading a help topic or setup anchor points at is pinned** by
  `test/core/help/help_hint_test.dart` (topics ×5 must match a guide
  heading) — rename a
  heading and the build, not the reader, breaks.
- The five guides stay structurally parallel: same image names, same
  heading skeleton. Verify with per-name `<img` counts when editing.

## The development mark has no feature flag (#917)

Every functionality lives behind a `WorkspaceFeature` — except this one.
A workspace's environment (`dev` / `prod`) drives the strip on every
screen and the watermark on every document, and a marker that can be
switched off marks nothing: the flag would be the first thing a
confused workspace turned off, which is precisely when the mark matters.
It is infrastructure, like the invite code, not a feature.

Two rules that go with it: the watermark OUTRANKS every other stamp a
page can carry (proforma, copy, erroneous, regrouped) — "this is not
real" is the fact a reader needs first — and only the OWNER (an active co-owner counts) may declare
a space production, enforced in `set_workspace_environment`, so an admin
cannot take the mark off the documents they issue.


## The platform-owner overview has no feature flag (#937)

The second exception, for the same reason as the first: a `WorkspaceFeature`
is a workspace's decision about itself, and the platform owner's overview
of EVERY workspace is not any workspace's decision. It is gated
server-side — `platform_admins` (never an e-mail check in a client), and
definer RPCs (`list_all_workspaces`, `workspace_owners`) that REFUSE anyone
else rather than answer emptily. Every read of another workspace's owners
is written to `platform_access_log`, readable by that workspace's owners.
An owner must always have an e-mail address (`user_has_email`, enforced at
`create_workspace` and `activate_co_owner`). Do not "fix" the missing flag.

The tax reference editor (#2477) is the same kind of tool and has the same
exemption: reference data is the platform's, not a workspace's. Everyone
signed in reads `tax_reference`; only `set_tax_reference` writes it, and it
refuses anyone but `is_platform_owner()` (and any delegated assistant token).
The screen is a section of the platform-owner list, not a flagged feature.

## The Features screen's process overview has no feature flag (#1327)

The third exception. The overview is a second presentation of the
registry itself, on the one screen where flags are managed: it reads the
stored feature map and writes nothing, so there is no functionality for
a flag to remove. A flag here would also be a switch that hides the way
flags are shown — turned off, it changes nothing a member can do and
only moves the owner's own settings screen. The switches stay one tap
away on the same screen, and every write still goes through
`featureFlagsToggleDelta`. When process activation writes flags (#1329),
that write is a functionality and follows the normal rule.

## Joining by invitation has no feature flag (#1652)

The person joining has no workspace yet, so there is no workspace whose
flags could be read: the invitation review, the typed join result and the
waiting screen exist before (or instead of) membership. The joining
workspace still decides everything that matters server-side: its code or
personal invitation, the role that code carries, and its validators'
admission of the `member_join` event (0052). `join_by_invitation` (0309)
only classifies and then calls the existing `join_workspace`. Do not add a
flag that a person without a membership could never have switched.

## A person's own conversations have no feature flag; a space's do (#1824)

Account messages and the unified inbox in Me › Messages belong to the
person, across every server, and no workspace owns them — so no
workspace's flag can switch them off, and their screen-capture
protection is always on. Everything that happens INSIDE or TO a space is
that space's decision and is flagged: `spaceInquiries` (the hosts'
Inquiries view, and whether the space's server answers a roster at all),
`messageForwarding` (forwarding, the lock and "What happened" on space
messages) and `captureProtection` (space threads). The server enforces
each with `feature_effective`; a client that cannot read another space's
flags (a space conversation opened from the inbox, an inquiry to a space
on another server) offers the action and lets the server refuse it.


## Connecting another server with your identity has no feature flag (#1834)

Connecting a participating installation belongs to the PERSON, like their
own conversations: it happens before (or without) any membership on that
server, so no workspace's flag could switch it, and the person's own
workspaces have no say over another server. What matters is decided by
the servers themselves: the target offers "Continue with Deskilo" only if
its operator configured the identity provider (`public_identity_authority`,
an operator setting, not a workspace one), the target verifies the binding
(`finalize_identity_binding`), and every space on it still decides any
request (contact, inquiry, membership) with its own flags and validators.
Connecting grants no membership, role or assistant eligibility. Demo and
tests never reach a real sign-in (`OfflineIdentityConnector`). Do not add a
flag that a person without a membership could never have switched.

## Seeing an organisation's houses has no feature flag; managing one does (#4006)

Me's grouping of an organisation's houses, the country and currency on every
business's line, and the list of the other houses in the chip's sheet and on
the desk's rail belong to the PERSON's layer. They show the businesses the
person is already an active member of. Like joining a business, they appear
when the server says an organisation exists, and no single business's flag
could switch off what the person sees across all of them. Creating and
managing an organisation (Settings › Organisation, and adding a house) is the
head business's decision and is flagged (`organisation`, #4004). The server
refuses each command when the head has the feature off. Do not add a flag to
the personal view of houses the person already belongs to.

## Master data lives on the Master data page (#4485)

Owner, 26 Nov: all master data is configured there. Every kind of master
data (anything a picker reads, or a configured list of a business) has a
card on Settings › Master data (`/settings/master-data`), and its editor is
reached from there. A new kind gets its `MasterDataKind` in
`lib/app/master_data/master_data_kinds.dart` (group, existing screen, the
features its route asks; the permission is its route's in `route_access.dart`)
and its line in `test/lint/master_data_registry_test.dart` in the SAME PR
that introduces it, and `/settings/master-data` in `route_access.dart` asks
the union of the kinds' permissions. The page itself has no feature flag: it
only opens existing screens, each behind its own feature and permission, and
a card is shown exactly to whom its screen opens. The list a picker reads is
always reachable — never hide its editor behind the flag of an advanced use
(the units, #4485).

A migration that changes a master's shape and carries its rows (a typed
text becomes a record, a setting's words become reasons) has a kept upgrade
fixture in the same PR (#4540): a pgTAP file with rows in the old shape, the
odd ones included (a word typed twice, a blank, a value no record matches),
the migration's own upgrade text between `-- BEGIN UPGRADE <file>` and
`-- END UPGRADE`, and assertions that nothing an owner entered is lost. A new
kind names its tables, and the migration its fixture, in
`test/lint/master_upgrade_fixtures_test.dart`.

## Validation domains grow in FOUR places (#767/#769)

A new server-side validation domain (`events_type_check` +
`validation_policies` check) is not finished until the SAME PR carries:
the client card in `validation_settings_screen.dart` (`_cardTypes` — the
price-negotiation domain shipped server-side in #739 and stayed
unconfigurable for weeks because this list lagged), the setup step that reaches the
card, and the guides' card count/list
×5. The events feed line must give validators what they DECIDE on (a
deviated amount shows the validated amount and the member's reason).

## The trailing chevron means one thing (#1182)

A `ListTile`'s trailing `Icons.chevron_right` says **"tapping this opens
something you can read or change"** — another screen, a sheet, a dialog.
It says nothing else, and it is the only thing that says it:

| the row | trailing |
|---|---|
| pushes a route, opens a sheet or a dialog | `Icons.chevron_right` |
| in Me: shows its value and is changed in the panel beside the page | nothing; there the chevron is kept for a row that leads to another page (`docs/design/ME_DESIGN_LANGUAGE.md` §7.1) |
| leaves the app | `Icons.open_in_new` |
| acts immediately — writes a file, fires a request | nothing; the subtitle says what happens |
| is a switch | the switch |
| is a destructive confirmation | nothing — it is not somewhere you go |

The screenshot review of 2026-09-13 found the app almost right and wrong
in two places, in opposite directions: *Workspace report* carried one
while producing a PDF like the five file rows around it, and *Price
negotiation* lacked one while opening a sheet like the two `_ManageTile`
rows either side of it. A chevron that sometimes means nothing teaches
the reader to stop looking at it.

## Printed reports: the window-envelope contract (#873/#874) — no exceptions

Every document the app posts is folded into a DL window envelope. These
millimetres are a **must**, not a preference, and they are measured from
the PAGE edge — never from the document's own margins, because the
envelope ignores those too.

| Zone | Band | Position |
|---|---|---|
| Sender | `header` | 20 mm from the left edge; **vertically the design's own margin** (`margin-top`, 8 mm in the shipped layouts — #902: the owner wants the letterhead at the top edge). It owns everything above 45 mm and no more |
| Recipient | drawn by the engine | 110 mm from the left (FR) or 20 mm (DIN), 45 mm from the top — 50 mm is the outer limit — inside an **85 × 40 mm** aperture |
| Identification | first lines of `body` | resumes at **90 mm**: the word *Facture*, the number, the issue date and the service date |
| Footer | `footer` | **pinned to the bottom of EVERY page**: bank details, seller address, contact |
| Page 2+ | `continuation` | a short strip naming the document — **never** the letterhead again |

**Three zones, always.** Header fixed to page one, body flowing, footer
fixed to every page. A band that flows where it should be fixed is a
defect, not a layout variant.

**Never put anything in 45→90 mm** other than the recipient. That band
is the aperture plus its tolerance; ink there is either invisible in the
envelope or collides with the address.

**The recipient block is mandatory.** A French invoice without the
buyer's name *and address* is non-compliant
([mentions obligatoires](https://www.economie.gouv.fr/entreprises/gerer-son-entreprise-au-quotidien/gerer-sa-comptabilite-et-ses-demarches/mentions-obligatoires-dune-facture-tout-savoir)),
and an empty aperture posts a blank window.

**Prove it on the artefact, never on the code.** Every one of these has
been wrong in a document that was printed, and each time the widget tree
looked right. So:

* `test/features/money/invoice_geometry_test.dart` is the gate — it
  inflates a generated PDF, walks the drawing operators keeping the
  translation stack, and asserts every zone in millimetres.
* `test/features/money/report_probe_test.dart` is the **local probe**:
  run it, paste a workspace's real bands into `_bands`, and it prints
  each zone with a verdict and writes the PDF to
  `build/pdf-conformance/` so it can be opened and folded.
* `lib/features/money/domain/report_conformance.dart` holds the numbers
  once, so the gate and the probe cannot drift apart.

Changing any of these millimetres means changing that file, and the
reason belongs in the commit message.

### US Letter has its own convention (#3981)

The table above is A4's. The numbers are a function of the paper, written
once in `packages/deskilo_document_model/lib/address_window_kind.dart`
(`AddressWindow.fieldOn(paper)`: left, top, width, height, the sender's
limit, where the flow resumes, the recipient's type size); A4 keeps the
values above exactly.

**Stock.** A US #10 envelope with one window on the left: 4 1/8 × 9 1/2 in
(104.8 × 241.3 mm); window 1 1/8 × 4 1/2 in (28.6 × 114.3 mm), 7/8 in
(22.2 mm) from the left edge and 1/2 in (12.7 mm) from the bottom (some
makers 5/8 in; the field is inside both). The sheet is folded in three,
address panel on top and outward, and sits at the bottom of the envelope.

| Zone | Letter, from the page edge |
|---|---|
| Recipient field | left **25.4**, top **56**, **83 × 21 mm** (56 → 77): five lines at 9.5 pt fit |
| Sender | owns everything above **50 mm** |
| Between | nothing but the recipient from **50 to 93 mm**, across the page |
| Flow | resumes at **93 mm** (the first fold is at 93.1 mm) |
| Footer, page 2+ | as on A4, measured from the Letter page's own height |

`left` and `right` both mean this one window on Letter (a #10 has no
right-hand window); `off` stays off. A design keeps the kind it chose and
prints correctly on either paper; a body stated at `90mm` under a named
window follows the paper's resume line. A design with an explicit
recipient frame is not touched.

**A recipient that does not fit is never dropped** (A4 and Letter alike). Both
engines lay the recipient out at the field's type size, wrapped at the
field's width, before placing it: if it fits the field's height it is placed
in the field; otherwise it is printed whole at the start of the flow, as when
the window is off for that document, and the field stays empty. The type
size is a named value of the field (`AddressField.fontSizePt`: 11 pt on A4,
9.5 pt on Letter, the size at which five lines, the name and four of address,
fit 21 mm). `tool/report.dart check` reports "N lines, M do not fit" and says
the document prints its recipient in the flow, so a design's author knows.

### The edges belong to the design (#902)

`<report-layout margin="20mm" margin-top="8mm" margin-bottom="8mm">` — the
side margin and the two vertical ones are stated apart; absent, both fall
back to `margin`. The letterhead rises to the top edge and the footer
drops to the bottom one WITHOUT moving the recipient aperture or the body
resume (both page-absolute). The engine prints the page count from page 2
only: a letter that fits one page says nothing about pages.

## Positioned report layouts (#875) — the CLI is the tester

A report kind may carry a **positioned layout**: XML (`<report-layout>`)
whose zones and elements state their own geometry in `mm`, `cm`, `px`
(the CSS pixel), `pt` or `%`. When a kind has a layout it **wins** over
its bands; when it has none, the bands print exactly as before. The two
engines coexist on purpose — a workspace moves one document at a time.

What the law asks of an invoice stands **outside every design**, and both
engines take it from the same `InvoicePdfRequest`: the file with its author,
its colour profile and `factur-x.xml` (`invoicePdfDocument`), the stamp, the
sentence on a voided invoice (`InvoiceSheet.legalBefore`), the detail pages
(`legalAfter`) and the signature. A design cannot leave them out, so whatever is added to one
engine is added to the other. `invoice_layout_complete_test.dart` prints an
invoice by the bands, by the standard letter and by an own layout.

**Never import a layout that has not been checked.** The runner is pure
Dart and needs no app:

```bash
dart run tool/report.dart describe                      # the vocabulary
dart run tool/report.dart sample --out /tmp/d.json      # every placeholder, filled
dart run tool/report.dart check  design.xml --data /tmp/d.json --out /tmp/d.pdf
```

`check` renders the sheet, measures every zone in millimetres against
the window-envelope contract above and prints a verdict; exit 0 is
CONFORMS, 1 is issues, 2 is a layout the engine cannot read (the message
names the element path). Open the PDF; fold it; only then import.

**Round trip is the workflow**: export the XML from the report designer,
edit it (a person or Claude), `check`, import. The exported file carries
its own editing reference, generated from the constants the reader
accepts — if the reader and the documentation ever disagree, that is a
bug in the generator, not something to patch in the file.

**Where things live, and what may not drift:**

- geometry constants: `packages/deskilo_document_model/lib/address_window_kind.dart`
  (`AddressWindow.fieldOn(paper)`) — the layout engine, the banded sheet,
  the harness and `check` all read these; change them there only, with the
  reason in the commit;
- the vocabulary: `report_layout/layout_xml.dart` (`LayoutXml`) — `describe`
  and the how-to block print these constants, never a hand-written list;
- the ink: `report_style.dart` — both engines and the on-screen mirror
  draw from it; a `<markup>` element must look identical to the same
  markup in a band;
- exceptions: `LayoutException` carries the element path, the underlying
  cause and its stack; a layout that fails at render time is TRACED and
  the bands print instead (the #470 contract). Never swallow it.

**Prove on the artefact.** `layout_render_test.dart` measures a
generated PDF; `report_cli_test.dart` runs the CLI cold. A layout change
that passes neither is not done.

## The identity form is ONE form (#886/#887)

A person's identity — first name, family name, company, street, postal
code, city, country, phone, e-mail, VAT id, legal id — is `PersonalInfo`
(`lib/features/profile/domain/personal_info.dart`), edited ONLY by
`PersonalInfoForm`, whether the person edits their own settings or an
admin edits a managed member. Never add a second address dialog or a
partial form. The two renderings documents print (`fullName`,
`postalBlock`) exist in Dart AND in SQL (`profile_full_name`,
`profile_postal_block`); when you change one, change the other and
keep `personal_info_test.dart` pinned to the SQL harness output.
Documents read `client_name` / `client_address` / `client_company` /
`client_phone` / `client_email`; the `<recipient>` element prints the
name over the block without a designer's help.

## Every migration ends with its version (#1312) — no exceptions

From 0226 on, the LAST statement of every file in `supabase/migrations/`
is `select public.set_deskilo_schema_version(NNNN);` with the file's own
number, and its second line is `-- risk: additive | transforming |
destructive` (a destructive one names the backup to take first).
`test/lint/migration_version_marker_test.dart` refuses the rest, and
`supabase/tests/database/28_schema_version.sql` proves the replay ends at
the last number.

The marker is the schema's version everywhere it matters — the doctor,
the app's startup check, the wizard's upgrade — because it is the one
signal written by the SQL itself, whichever way the SQL arrived. Never
compute a version from `supabase_migrations` row counts or names.

**Effect on apps (ADR 0053, #3728).** The decision is
`docs/decisions/0053-compatibility-of-app-installation-and-features.md`. Every
migration after it keeps an older app right:
- a function keeps its meaning for a caller that does not send a new
  parameter (the parameter has a default that reproduces the old behaviour);
  a changed signature is a new function;
- a column or a status value is never given a second meaning;
- an object the app writes whole is merged on the server, never replaced;
- add, move the readers, remove: nothing is removed or narrowed before the
  installation's floor was raised past the last app that read the old shape
  (the floor does not exist yet, so for now: nothing is removed);
- from the next migration on, the line after `-- risk:` is
  `-- apps: additive | needs app at least N | breaks apps below N`. The lint
  that requires it is K4 (#3731, `test/lint/consumer_contract_test.dart`,
  scanner `tool/migration_apps.dart`): `additive` drops, renames and changes
  no function's parameters without defaults (a function dropped and created
  again in the same file to add a defaulted parameter is judged by its new
  list, and an old parameter keeps its default); `breaks apps below N` raises
  `deskilo_app_floor()` to N in the same file. The PR text and the ready line
  carry one sentence: what an app of the last release does after this
  migration (the database job's consumer-contract step proves the structure).
Anything stored or exchanged with a version of its own gets a row in that
record's table, with what its reader does with a higher version (refuse,
ignore, show generically); reading an unknown or missing value as a known
one is not allowed. A server value becomes an enum with an explicit
`unknown` that keeps the raw text and allows no action (K3, #3730):
`test/lint/unknown_wire_value_test.dart` refuses `values.byName` in the
domain, data and package layers and lets the fallbacks to a known state
only fall; `wire_switch_throw_test.dart` counts the throwing ones.

**The gate this feeds has no feature flag.** A server older than the app
sends every route to `/server-update` (`lib/app/schema_gate.dart`); the
flags live on that server, so a flag could not be read to switch the gate
off, and the one workspace that most needed the gate would be the one
whose stale schema answered wrongly. It is infrastructure, like the Server
screen and the development mark. Only `behind` blocks; `unknown` (offline)
never does.

## One feature branch at a time — the registries are append-at-one-spot

Every functionality adds itself to the SAME lines, which
`dart run tool/new_feature.dart` writes: the `WorkspaceFeature`
enum and manifest, `feature_names.dart`, `feature_copy.dart`,
what it does when it is off (`--when-off`, `feature_when_off_*.dart`), the
process catalogue, the file budgets, the
placeholder list and its pin. Two branches cut from the same master
that both add there CONFLICT on merge, and the merge-and-regenerate
repeats for every branch behind. So: cut a branch from master, open its PR, merge it, THEN
cut the next — or, when work must overlap, stack the second branch on
the first and merge them in order. Never run several registry-touching
PRs side by side (2026-09-05: five did, and each landed only after a
hand-merged rebase).


## System columns on every table (#992) — no exceptions

Every table of the public schema carries six technical columns the
core relies on: `created_datetime`, `modified_datetime`, `company_id`
(the workspace), `site_id`, `created_by_user`, `modified_by_user`. One
trigger, `system_columns_stamp()`, stamps them on every write; one
helper, `ensure_system_columns('<table>')`, adds the columns, the
trigger and the backfill (migration 0183 ran it over every table that
existed). **Every `create table` from now on is followed, in the same
migration, by `select public.ensure_system_columns('<table>');`** —
`test/lint/system_columns_test.dart` refuses a migration that forgets.
The existing columns (`created_at`, `workspace_id`, `created_by`…) stay:
the six are additions, never replacements, and readers keep working.
**The server owns them** (0184): a client value for any of the six is
ignored, the creation stamp never moves, the modification stamp is
always the server's clock and the caller, `company_id`/`site_id` are
derived from the row's own keys, and two check constraints hold the
invariants. **The app reads them as one value**: every entity mapped
from a row implements `SystemStamped` and takes
`system: SystemColumns.fromRow(row)` (`packages/deskilo_money_kernel/lib/src/system_columns.dart`);
the client never names one of the six in a payload — both are lints.
A guard that compares whole rows subtracts `system_column_names()`.
ADR 0018 has the reasoning. The rule is not specific to DesKilo: any
new project starts with these six columns on its first table.

**And its guards from one call (#4399).** From 1018 on, the same
migration calls `select public.ensure_table_guards('public.<table>',
<read permissions>, <write permissions>);` (1017): row level security, the
`<table>_select` read policy (the business's members, or whoever holds a
read permission named), `<table>_insert`, `_update` and `_delete` (one per verb, never `for
all`, so writing never grants a read) only where write permissions are
named, the restrictive `mcp_delegated_deny`, and `personal_native_session`
for a table without `workspace_id`. Those policies are never written by
hand — `test/lint/table_guards_test.dart` refuses a migration that does.

## The cache belongs to one person on one server (#1124)

A cached row is a row somebody was allowed to read at the moment it was
written. Nothing about that permission survives a sign-out, so **every
cache key is namespaced by the backend the process booted against plus
the signed-in user**, and the namespacing lives in `ScopedCacheStore`,
not at the call sites. Read the cache through `cacheStoreProvider` and
you get the scoped store; a repository that builds a `FileCacheStore` of
its own walks around the whole rule, and `test/lint/sign_out_test.dart`
refuses it.

Signed out there is no scope: reads miss and writes are dropped. An
anonymous session has no rows worth persisting, and anything it did
persist would be read by whoever signs in next.

**Sign out through `signOutAndForget(ref)`, never
`authRepository.signOut()`.** It wipes the scope and *then* ends the
session, in that order, because the scope is resolved from the current
user — afterwards the sweep is a no-op that reads like a success. The
same lint pins that ordering and the single entry point.

The general form, from the review that prompted this: **a stored artefact
must name the context it was made in.** A cache entry, a queued write, a
pending-deletion journal — each one is a promise made under one identity
against one server, and replaying it under another is the defect whether
or not the server would have refused the request.
## A grant row never proves access (#1120)

A table whose name ends in `_grants`, `_shares`, `_invitations` or
`_permissions` hands out access to something else. **It carries a SELECT
policy and nothing else** — no INSERT, no UPDATE, no DELETE, and no
policy without a `for` clause, which is `FOR ALL` and is the one that
gets added by accident. Rows arrive through a `SECURITY DEFINER`
function whose FIRST statement checks ownership of the **resource**, not
of the row being written. `test/lint/grant_table_policy_test.dart`
refuses the rest.

The reason is a real defect in a sibling app, found by an external
reviewer. Its share table accepted a client INSERT when
`owner_id = auth.uid()`. That predicate proves who wrote the grant row.
It proves nothing about the resource the row points at — so anyone
holding a resource id could write a formally valid grant naming
themselves as both owner and recipient, and the shared-read policy, which
matched on resource id and recipient and never compared the resource's
real owner, then evaluated to true.

Two halves, and both are needed:

1. **Writing.** No client write policy at all. Not a narrow one — none.
2. **Reading.** Nothing is readable *because a grant row says so*. The
   read predicate starts from the resource, reads its owner and its
   visibility, and reaches the grant last. A stale grant on a resource
   whose owner has withdrawn sharing grants nothing. One predicate, used
   by the policy AND by every RPC that applies the resource, so the two
   cannot drift — `workspace_template_readable` is the worked example.

And prove it with three principals — owner, invited, **stranger** —
against real PostgreSQL, rolled back. An expression model would not have
caught the composite-key variant, and a "stranger" who turns out to hold
the right legitimately proves nothing: the first run of this harness
picked a stranger who was an owner of the workspace's own dev twin, and
read the row for a perfectly good reason.

Publishing a snapshot of a workspace is a second, separate question.
`strip_template_plan` removes prices, plan-image storage paths, the
background path and the site name before the row is written — server
side, where a client cannot skip it. The images are not cosmetic:
`merge_floor_plan` rewrites a stored path to the TARGET workspace and
returns the pair as a copy job, so a template that kept them would have
the applying workspace ask storage to copy files out of a stranger's
prefix.

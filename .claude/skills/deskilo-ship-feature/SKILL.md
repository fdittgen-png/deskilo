---
name: deskilo-ship-feature
description: The DesKilo issue-to-merge ritual — claiming work beside other agents, one registry-touching branch at a time in its own worktree, the feature-flag checklist (enum, manifest, names, ARB fragments ×5, its setup step, process catalogue, server registry migration, featureAssessments), code rules, the local gates (dart analyze, lint tests, the shared suite lock, preflight --list), docs in the same item, Refs vs Closes, and the READY push to the merge queue. Trigger at the start of any DesKilo issue (feature or fix), when adding a WorkspaceFeature, route, permission or validation domain, before any push, or when another agent's work overlaps yours.
---
# Ship a feature in DesKilo

The rules are binding in `docs/AGENT_RULES.md`; this skill is the how.
Its first table, `docs/AGENT_RULES.md#what-you-change-what-to-read`, names the
sections your change needs: read the first row and your row, not the whole file.
Migrations: `deskilo-supabase-migration`.

**Essentials**
1. Issue first; claim it; one registry-touching branch at a time, in your own worktree.
2. Every functionality behind a `WorkspaceFeature` — the §1 checklist in ONE commit.
3. Strings only in `lib/l10n/_fragments/*_{en,fr,de,es,it}.arb`; every parameter has its point in the configurator in the same item.
4. One check before READY: `check.sh` (a migration, or more than 500 test files) or `preview.sh` (everything else), §3; the full suite runs in CI only.
5. `Refs #N` unless the whole acceptance is met; no tool/AI mention anywhere; READY = a refs/ready push the merge queue trains (§5).

Lessons by topic, with their incidents: [reference.md](reference.md).

## 0. Before code
- A GitHub issue exists. Programme selection (what to take next) lives only in
  [#3542](https://github.com/fdittgen-png/deskilo/issues/3542), the one queue.
  Read the selected issue, its later
  corrections and the current claims, not the whole backlog. An already-decomposed
  issue is implemented as it stands; `epic-triage` is only for work that is NOT yet
  a scoped issue and whose size is genuinely unclear. Run `git log origin/master --grep '#N'`
  first: issue bodies go stale and checkpoints may already be merged.
- **Other agents (Codex, other sessions) push as the same GitHub user**, so
  `gh pr list --author @me` is not "mine". Read `.agent-work/*.json`, the tail of
  `.agent-work` claims, open PRs and the issue's last comments; write your own claim
  (`.agent-work/<issue>.json`).
- **Own worktree**: `git worktree add <path>/deskilo-<issue> -b <branch> origin/master`,
  where `<path>` is beside the checkout, or any temporary folder,
  then `python3 scripts/worktree_prepare.py --resolve` in it. This resolves
  the root and independent sibling packages, checks the pinned toolchain and
  refuses a package mapping to another checkout. It never creates a shared
  STORE/FOSS workspace. For database-dependent work add `--require-database`
  or explicitly `--database-ci`; tool readiness is not executed test evidence.
  Never switch branches in a shared checkout, and never while a suite runs in it.
- **One registry-touching branch at a time** (AGENT_RULES "One feature branch at a
  time"). Stacking is the exception — see reference.md.
- Flutter **3.47.5** only (`.flutter-version`).

## 1. The flag ritual (every functionality, forever — AGENT_RULES "Feature management")
Edit ALL of these in the same commit:
1. `lib/features/workspace/domain/workspace_feature.dart` — enum value
   (append at the end) + `featureManifest` entry (`requires:`, default) — the
   entries live in plain libraries beside it, in display order: `feature_manifest_early/mid/late.dart` (#2386, #4408): append to the late one (a stock flag to `feature_manifest_stock.dart`).
2. `feature_names.dart` — label; `features_screen.dart` — description.
3. ARB fragments: keys `featureXxx`, `featureXxxDesc` + the feature's strings (§2 Strings).
4. Its setup level and reach: a feature belongs to a level (`setup_level_catalogue.dart`) and a
   setup step reaches its screen (`setup_step_reach.dart`); `setup_step_coverage_test` stays at zero.
5. `workspace_process.dart` — primary subprocess or explicit internal reason;
   `dart run tool/build_process_catalogue.dart`.
   The feature's Demo use case goes into the reference organisation: the head Atelier du Marché (`ws-1`), or the house of the country the feature is tied to, with the reason in `_elsewhere` of `demo_scenarios_test.dart` (a check reads only the business its scenario names).
6. `lib/features/workspace/domain/feature_lifecycle.dart` — the flag's
   `featureAssessments` line (#1850): `_legacy`/unreviewed until a review names
   evidence ids from `docs/product/capabilities.json`; maturity never gates
   anything. A removed flag's key moves to `retiredFeatureAssessments`.
7. **A migration** carrying the rows `dart run tool/build_feature_registry_sql.dart` prints
   (the server's copy of the manifest, #1333; a row insert since 0949, never a restated function). A server gate calls
   `public.feature_effective(ws, 'key')`, never reads the flag by hand.
8. Routes: `lib/app/router.dart` GoRoute with a `featureEnabled(...)` redirect + a RouteRule. Every page is reachable
   from the menu (#4673, `test/lint/route_reachability_test.dart`): a menu entry opens it and its `place:` is that
   entry, or its parent's page links it and the RouteRule names that parent (`openedFrom:`, or a place whose entry
   opens the parent). A page no entry opens and no page links is the bug the lint finds.
9. Budgets: use `dart run tool/code_health.dart --baseline` and its current
   reviewed rules. Do not hand-edit a budget or disconnect a configured consumer
   just to satisfy a numeric limit; use a cohesive value/contract instead.

**No count pin to bump** (#2058): `feature_registry_test` checks manifest/name/
tier/dependency completeness and that every key any migration ever registered is
live or retired; `route_registry_test` reads the LIVE router and resolves every
deep link with all features off against a reviewed set — a route no flag owns
joins that set deliberately. What still pins: a **default-off** flag joins
`defaultOffFeatures` (`workspace_feature_test`) and `featureManifest.length - N`
(`features_screen_test`, whose viewport grows with the list); a flag in a process
moves `process_overview_test`'s fixture; a default-ON child of a default-OFF
parent breaks `template_contract_test` (reference.md "Flags").

A new kind of master data (a list a picker reads, or a configured list of a
business) gets its card on the Master data page in the same item: a
`MasterDataKind` in `lib/app/master_data/master_data_kinds.dart` and a line in
`test/lint/master_data_registry_test.dart` (AGENT_RULES "Master data lives on
the Master data page", #4485).

Other registries: validation domains grow in FOUR places (AGENT_RULES); a new
`WorkspacePermission` needs the SQL catalog (`deskilo-supabase-migration`);
placeholders have their own pin (`deskilo-reports`); a new configuration domain
needs the deployment entity registry (reference.md "Flags").

## 2. Code
- AGENT_RULES "Coding rules" apply. `domain/` is pure Dart (no Flutter, no l10n) — the CLI imports it.
- `catch (e, st)` + TraceLogger; `// trace-exempt: <reason>` marker when rethrowing.
  A `} on T {` clause is held too: per-area ceilings in `no_silent_catch_test` (#4410)
  for untraced clauses and for markers, down only.
- **Strings.** `lib/l10n/app_<locale>.arb` is GENERATED — edit
  `lib/l10n/_fragments/<topic>_<locale>.arb` ×5, then
  `dart run tool/build_arb.dart && flutter gen-l10n` and commit both outputs (CI's
  l10n gate rebuilds from the fragments). No `{` in message text unless it is an ICU
  placeholder. `Text` literals are read by `tool/l10n_audit` (#2055, wrapped lines
  included): only `context.l10n.x` (never null, #2388 — no Dart-side English) or a literal made of interpolations passes.
  Reach for `MaterialLocalizations` before inventing a key for a generic action.
- **Codegen.** A freezed class or a `@riverpod` provider body change changes its
  `.g.dart`: `dart run build_runner build --delete-conflicting-outputs`, commit the
  output. If a full run hangs in a worktree, use `--build-filter 'lib/<path>/<file>.g.dart'`
  (macOS has no `timeout`); a stale `build.dart.aot` holds the lock (reference.md "Tooling").
  Before a filtered run, record existing generated-file edits/deletions. Review
  its result and restore only unrelated generated output that THIS run deleted
  and which was clean beforehand; never blanket-restore pre-existing work.
  A failed or hanging generator is a blocker to diagnose, not a full-run loop.
- **File length.** A file over the length budget is split at a real boundary by the
  change that touches it, never on its own; no forwarding classes to shorten a file.
- **Never `dart format` an existing file** — the repo is not format-clean and one
  file yields hundreds of churn lines. Format only files you created; hand-place
  edits elsewhere at the surrounding indentation. Never format whole directories.

## 3. Verify
```bash
python3 scripts/worktree_prepare.py          # check-only; do not hide unresolved packages
~/.claude/lane-tools/tests.sh <your tests>   # while working: only the touched tests (up to 5 files: the guarded runner)
python3 ~/.claude/lane-tools/db.py 961 341   # a migration or pgTAP: replays, writes the snapshots, runs these files; seconds
# done and committed: ONE of these two, on the final head
~/.claude/lane-tools/check.sh                # with a migration, or more than 500 picked test files: about 6 minutes;
                                             # exit 6: this Mac is busy, the LINT-PREVIEW it names runs the tests
~/.claude/lane-tools/preview.sh              # every other item: one run in CI, green merges directly
```
Both rebuild the generated files this change makes stale first (`regen.sh`); review that diff, commit it, start again.
A red answer names everything: fix all of it, then ask once more. On a machine without them:
`dart run tool/preflight.dart --list`, ONLY the generators it names, `dart analyze --fatal-infos`, and its printed
`flutter test` line with the lint folder.
Never run `tool/preflight.dart` in full on this machine: its build_runner step can hang.

**Receipt** (one line in the READY note, not a committed file):
`candidate/tree | implicated generators + actual exits | analyze/lint/affected tests + exits | generated diff reviewed | NOT RUN/BLOCKED evidence + precise reason`.
A source change after it invalidates its affected evidence. PASS, FAIL, NOT RUN and BLOCKED stay distinct.

**The full suite runs in CI only** — never `flutter test` without a path before a
push (the quality train runs it on every item; local full suites on a shared machine
starve each other). Read the verdict line (`CHECK GREEN <sha>`, `tests: exit 0`), never a piped exit code.
Never `pkill -f flutter` / `flutter_tester` — it kills other agents' runs. A file
that fails only under load: rerun it alone, and name the flake in the READY note rather
than skip the gate. Docs-only changes need only the lint/doc tests.

## 4. Docs in the same item
The functionality's guide section in all five languages, citing the issue number, +
`dart run tool/build_help.dart` (how: `deskilo-documentation`). An ADR in `docs/decisions/NNNN-*.md` for a decision;
`docs/AGENT_RULES.md` for a rule the next agent must obey. When you change a rule,
grep the whole repo (skills, commands, workflow comments) for its old wording.

## 5. READY → merge
- Conventional commit title with `(#issue)`. `Refs #N` for a partial
  item, `Closes #N` only when the whole acceptance is met (AGENT_RULES "Ready, Done
  and closure"); a partial landing gets an issue comment — what landed, what
  remains, the files, the next step. `Closes #a and #b` closes only `#a`.
- No tool or AI mention in commits, issues or code; no co-author trailer.
- READY only on a green verdict for the committed sha: push `refs/ready/<branch>` with
  the evidence in the READY note, `CHECK GREEN <sha>` (with `database green here`
  for a migration), the lint-preview run id for any other item. The merge
  queue trains it and autopilot batches it; there is no pull request, watcher or
  auto-merge step. A migration item pushes `refs/mig/N` with it (`deskilo-supabase-migration` §1).
- **int moved under your item: rebase onto the int tip once before the READY push.**
  Reconcile producer/consumer semantics before resolving conflicts. Regenerate
  affected outputs from the resolved source using their trusted generators;
  preserve unrelated staged/working edits. Hand-written conflicts require a
  semantic merge and affected tests, never blind concatenation or line-deduping.
  Never `for f in $files` in zsh: it passes all paths as one
  argument and conflict markers get committed. `git grep -l '^<<<<<<<'` before
  every push. If it conflicts again, stop and report.
- **A stacked branch is rebuilt on int by `git rebase --onto <int tip> <its true base> <branch>` or by merging, never by applying a diff taken against another head**: a diff against a head that predates a later commit of the base silently reverts that commit (#4385 reverted the 494 date fix). Before the READY push, compare the tree of the rebuilt branch with what the squash of the original would give (`git diff <original head> <rebuilt head> --stat` shows only the base's own commits).
- A superseded branch is deleted, not merged (reference.md "Working beside other agents").
- Record non-obvious lessons in the memory file or a skill's reference.md, not in the wiki.

# The development factory's machine tools

These scripts run DesKilo's parallel development: a Coordinator, a Lead and two or three lane sessions, integration branches, a merge queue and an automatic batch pipeline. The process they serve is described on the wiki page [Delivery pipeline](../../docs/wiki/Delivery-Pipeline.md), which also has the full setup steps. The prompt that starts such a team in another repository is on the page [Start a team of agents](../../docs/wiki/Agent-Team-Prompt.md).

| Folder | Installed to | What it is |
|---|---|---|
| `hooks/guarded-flutter-test.sh` | `~/.claude/hooks/` | The only way to run Flutter tests on the machine. It holds a main test slot and two small ones (1–5 single test files each, opened only while enough memory and disk are free), refuses more than 40 separately started files, serves short runs first, and kills a run that grows past its memory caps. |
| `hooks/require_guarded_flutter_test.py` | `~/.claude/hooks/` | A PreToolUse hook that refuses a bare `flutter test`, so every session goes through the guard. It protects the machine's memory from cooperating sessions; it is not an access control. |
| `lane/check.sh` | `~/.claude/lane-tools/` | The one check before READY of an item that gets a merge run (a migration, or more than 500 picked test files): generators, analyzer, `test/lint`, `test/i18n`, changed tests, tests of changed tools, secret scan, package suites, `sql_check.sh` and the whole pgTAP suite (`db.py`). The source rules (`rules.py`) and the analyzer come first, and a red one ends the check after three to five minutes; the long tests leave out what the rules have shown green. A green check takes 6 to 9 minutes. When the long test slot is taken it hands the analyzer and the tests to `preview.sh` instead of waiting. |
| `lane/preview.sh` | `~/.claude/lane-tools/` | The one check of every other item: the generators, the source rules (`rules.py`) and the tests that hold a list the change belongs in (`first_tests.txt`) here, then one lint-preview run in CI with the tests of the touched areas. After a green run of the same branch, `since_green.py` decides whether what came since is small enough to be proved here. |
| `lane/tests.sh` | `~/.claude/lane-tools/` | Any longer list of test files or folders, bundled into a few processes by the merge run's own script, about forty files each. A run the guard stopped starts once more in smaller bundles, never file by file. |
| `lane/lists.sh` | `~/.claude/lane-tools/` | The five tests that ask for each new page, provider, write or nightly job by name, in about 90 seconds. Run once on the committed work before `check.sh`; it ends at once when nothing in the change can be on a list |
| `lane/db.py`, `lane/pg/` | `~/.claude/lane-tools/` | The machine's own database: replays the migrations on PGlite (Postgres 17 in WebAssembly), writes the contract, the policy list and the function snapshots, and runs the pgTAP files named by number, or all of them. `pg/platform.sql` and `pg/extension` stand in for what the hosted platform provides. |
| `lane/rules.py`, `rules_first.txt`, `rules_seconds.txt` | `~/.claude/lane-tools/` | The rules of `test/lint` and `test/i18n` that need no Flutter, on plain Dart, without the test slot. `--left` lists what only CI checks. |
| `lane/red.py`, `lane/merge_int.sh`, `lane/contract_merge.py`, `lane/anchor_check.py` | `~/.claude/lane-tools/` | What a red run found, in one answer; the merge of the newest integration branch with its generated files, and the release texts of both sides (`notes_join.py`); the check of patch anchors on old functions. |
| `lane/sql_check.sh` | `~/.claude/lane-tools/` | Parses each changed migration and pgTAP file with the real Postgres parser (`sql_parse_check.py`, in a virtual environment `sqlparse-venv` with the package `pglast`) and compares snapshots, digests and migrations (`snapshot_check.py`). No database. |
| `lane/regen.sh`, `lane/provider_hash.dart`, `lane/analyze.sh`, `lane/tool_picks.py`, `lane/word_picks.py`, `lane/walk_picks.py`, `lane/export_look.py`, `lane/lane_map_picks.py`, `lane/lane_map.txt` | `~/.claude/lane-tools/` | Their parts: the generators a change makes stale, the new hash of a provider whose body alone changed (the generator is needed only for the providers it names), the analyzer one run at a time, the tests that import or name a changed tool, those that still hold a text the change took away, the journeys of the browser walk that tap or read a word it took away or moved, the imports a new export makes unnecessary, and the tests a changed path adds. |
| `lane/ram.py` | `~/.claude/lane-tools/` | One memory budget for every heavy job of all sessions: the other tools book their share and wait for room. `check` names what could exhaust the machine, `status` shows who holds what, `run NAME MB -- COMMAND` runs any other large job inside the budget. |
| `lane/issue_queue.py` | `~/.claude/lane-tools/` | What of the open issues can start now (`--next`), what an issue waits for (`--why 5795`), and without an option where a brief, the blockers on GitHub and #3542 contradict each other: about ten seconds for 170 open issues. It only reads; `--fix` sets the blockers that a brief names after "After" and GitHub does not know. |
| `lane/session_start.sh` | `~/.claude/lane-tools/` | What a session needs at its start in one answer: memory, disk, queue, numbers in use, what can start now, worktrees, its handoff note. The skills `deskilo-coordinator`, `deskilo-lead` and `deskilo-lane` call it. |
| `lead/` | `~/.claude/lead-tools/` | `autopilot.sh` (watch the batch PR, merge on green, after-merge, open the next PR; it merges only a same-repository PR whose head is the batch's own int head), `take_master.sh` (merges the newest master into a batch before it is merged, and the batch into the next one; the checks then run again), `walk_batch.sh` (the browser walk of a batch, started by the autopilot when it opens the PR; nothing waits for it), `day_batch.sh` (the database tests of a batch as if it were 45 days later, started and logged beside the walk; nothing waits for it), `after_merge.sh` (applies only the migrations that are in the batch head; a step that stays undone after three tries ends it with `INCOMPLETE` and its name), `dictionary_pickup.sh` (puts the refreshed data dictionary on the next batch), `watch_pr.sh` (waits for the checks of the batch PR, until version 4 not for the installer jobs when all else and the walk are green), `batch_generated.sh` (names a generated file of a batch that is out of date), `disk_clean.sh` (removes caches that can be built again when the disk is short), `wait_event.sh` (waits in the background for something to do and says what it is, so that no session looks at the clock; it reads the log of the merge queue), and the batch gates `pre_pr4.sh` / `pre_pr5.sh`. |
| `lead/merge_queue.sh`, `merge_item_regen.sh`, `tree_check.sh` | `~/.claude/lead-tools/` | The merge queue: it tests the branches that are handed in and merges the green ones into the open integration branch, one commit per item (`merge_item_regen.sh`, which rebuilds the generated files on the way). `tree_check.sh` proves the merged commit before it is pushed when the integration branch has moved since the green run. `num10.sh`, `gen_run.sh`, `audit_refresh.sh` and `baseline_merge.py` are their parts. Two steps that are switched off or only send a message call `renumber_item.sh` and `restack_ping.sh`, which are not in this folder. |

Install or refresh them from a checkout:

```bash
mkdir -p ~/.claude/hooks ~/.claude/lane-tools ~/.claude/lead-tools
cp tool/factory/hooks/* ~/.claude/hooks/
cp -R tool/factory/lane/*  ~/.claude/lane-tools/
cp tool/factory/lead/*  ~/.claude/lead-tools/
chmod +x ~/.claude/hooks/*.sh ~/.claude/lane-tools/*.sh ~/.claude/lead-tools/*.sh
```

`db.py` needs Node and the npm package `@electric-sql/pglite` 0.3.16, unpacked to `~/.claude/lane-tools/pg/pglite`. After a tool has changed on the machine, `bash tool/factory/mirror.sh` copies it back into this folder.

To replace a hook while test runs are in flight, write the new file next to it, check it with `bash -n`, then `mv` it into place. bash reads a running script as it goes, so an in-place edit breaks runs that are already going.

Variables, all with defaults:

| Variable | Default | Used by |
|---|---|---|
| `LEAD_TOOLS` | `~/.claude/lead-tools` | the Lead scripts and their run state (PR bodies, logs) |
| `FACTORY_ROOT` | `~/orgcowrk` | the root checkout, kept detached at master |
| `FACTORY_MAIN_WT` | `~/deskilo-wt/main` | a clean worktree that `after_merge.sh` works in |

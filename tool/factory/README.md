# The development factory's machine tools

These scripts run DesKilo's parallel development: a Coordinator, a Lead and three lane sessions, integration branches, a merge queue and an automatic batch pipeline. The process they serve is described on the wiki page [Delivery pipeline](../../docs/wiki/Delivery-Pipeline.md), which also has the full setup steps.

| Folder | Installed to | What it is |
|---|---|---|
| `hooks/guarded-flutter-test.sh` | `~/.claude/hooks/` | The only way to run Flutter tests on the machine. It holds a main test slot and a second, small one (1–5 single test files, one at a time, opened only while enough memory and disk are free), refuses more than 40 separately started files, serves short runs first, and kills a run that grows past its memory caps. |
| `hooks/require_guarded_flutter_test.py` | `~/.claude/hooks/` | A PreToolUse hook that refuses a bare `flutter test`, so every session goes through the guard. It protects the machine's memory from cooperating sessions; it is not an access control. |
| `lane/check.sh` | `~/.claude/lane-tools/` | The one check before READY of an item that gets a merge run (a migration, or more than 500 picked test files): generators, analyzer, `test/lint`, `test/i18n`, changed tests, tests of changed tools, secret scan, package suites, and `sql_check.sh`; about 6 minutes, every red in one answer. When the long test slot is taken it hands the analyzer and the tests to `preview.sh` instead of waiting. |
| `lane/preview.sh` | `~/.claude/lane-tools/` | The one check of every other item: the generators here, then one lint-preview run in CI with the tests of the touched areas. |
| `lane/tests.sh` | `~/.claude/lane-tools/` | Any longer list of test files or folders, bundled into a few processes by the merge run's own script, about forty files each. A run the guard stopped starts once more in smaller bundles, never file by file. |
| `lane/sql_check.sh` | `~/.claude/lane-tools/` | Parses each changed migration and pgTAP file with the real Postgres parser (`sql_parse_check.py`, in a virtual environment `sqlparse-venv` with the package `pglast`) and compares snapshots, digests and migrations (`snapshot_check.py`). No database. |
| `lane/regen.sh`, `lane/analyze.sh`, `lane/tool_picks.py`, `lane/lane_map_picks.py`, `lane/lane_map.txt` | `~/.claude/lane-tools/` | Their parts: the generators a change makes stale, the analyzer one run at a time, the tests that import or name a changed tool, and the tests a changed path adds. |
| `lead/` | `~/.claude/lead-tools/` | `autopilot.sh` (watch the batch PR, merge on green, after-merge, open the next PR; it merges only a same-repository PR whose head is the batch's own int head), `after_merge.sh` (applies only the migrations that are in the batch head), `watch_pr.sh`, and the batch gates `pre_pr4.sh` / `pre_pr5.sh`. |

Install or refresh them from a checkout:

```bash
mkdir -p ~/.claude/hooks ~/.claude/lane-tools ~/.claude/lead-tools
cp tool/factory/hooks/* ~/.claude/hooks/
cp tool/factory/lane/*  ~/.claude/lane-tools/
cp tool/factory/lead/*  ~/.claude/lead-tools/
chmod +x ~/.claude/hooks/*.sh ~/.claude/lane-tools/*.sh ~/.claude/lead-tools/*.sh
```

To replace a hook while test runs are in flight, write the new file next to it, check it with `bash -n`, then `mv` it into place. bash reads a running script as it goes, so an in-place edit breaks runs that are already going.

Variables, all with defaults:

| Variable | Default | Used by |
|---|---|---|
| `LEAD_TOOLS` | `~/.claude/lead-tools` | the Lead scripts and their run state (PR bodies, logs) |
| `FACTORY_ROOT` | `~/orgcowrk` | the root checkout, kept detached at master |
| `FACTORY_MAIN_WT` | `~/deskilo-wt/main` | a clean worktree that `after_merge.sh` works in |

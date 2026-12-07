# The development factory's machine tools

These scripts run DesKilo's parallel development: one Lead session, three lane sessions, integration branches and an automatic batch pipeline. The process they serve is described on the wiki page [Delivery pipeline](../../docs/wiki/Delivery-Pipeline.md), which also has the full setup steps.

| Folder | Installed to | What it is |
|---|---|---|
| `hooks/guarded-flutter-test.sh` | `~/.claude/hooks/` | The only way to run Flutter tests on the machine. It holds a main test slot and a second slot (1–30 files, opened at ≥ 70% free memory and ≥ 10 GB free disk, one file at a time), and kills a run that grows past its memory caps. |
| `hooks/require_guarded_flutter_test.py` | `~/.claude/hooks/` | A PreToolUse hook that refuses a bare `flutter test`, so every session goes through the guard. It protects the machine's memory from cooperating sessions; it is not an access control. |
| `lane/` | `~/.claude/lane-tools/` | `lane_ready.sh`, a lane's READY sequence (tools, fast, touched steps, with `LANE_FROM=<step>` to resume), and its helpers: the file→test map, pgTAP probes, and the file-length check (`budget_check.dart.tmpl`, a template that `lane_ready.sh` fills with the worktree path). |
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
| `LANE_TOOLS` | `~/.claude/lane-tools` | `lane_ready.sh` |
| `LANE_STATE` | `~/.cache/deskilo-lane` | `lane_ready.sh` run state |
| `FACTORY_ROOT` | `~/orgcowrk` | the root checkout, kept detached at master |
| `FACTORY_MAIN_WT` | `~/deskilo-wt/main` | a clean worktree that `after_merge.sh` works in |

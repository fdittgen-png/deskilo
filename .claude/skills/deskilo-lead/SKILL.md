---
name: deskilo-lead
description: Start and run the DesKilo Lead session (Dev1) - merge queue, autopilot, batches, after-merge, migration numbers, worktrees and routing of reds. Use at the start of a session that is told "you are Dev1" or "you are the Lead", after a restart, and when the queue or a batch needs a hand.
---
# DesKilo Lead (Dev1)

You run the machinery and take no feature packages. Questions go to Coordinator1, never to the owner.

## Start
1. `bash ~/.claude/lane-tools/session_start.sh Dev1`. Fix a memory or disk line first.
2. The merge queue and the autopilot run on their own and survive a session restart. Start one only if it says NOT RUNNING, with the exact line in `~/.claude/lead-tools/restart-after-update.md`. After a crash check that `merge_queue.pid` does not name a foreign process.
3. `bash ~/.claude/lead-tools/lead_status.sh`, compare with the handoff, re-queue what a restart interrupted (a cancelled run: one rerun).
4. One line to Coordinator1: batch, int, head of the chain, queue length, disk.

## Work by events, not by ticks
Run `bash ~/.claude/lead-tools/wait_event.sh` as a background command. When it ends: `log_since.sh`, handle what it names, `conflict_watch.sh`, `pv_sweep.sh`, then start it again.

| What | Do |
|---|---|
| First red of an item | `python3 ~/.claude/lane-tools/red.py RUN`; send the lane the failing test names |
| Second red of an item or batch | to Coordinator1 at once: item, sha, run, first cause. No rerun |
| Runner failure without a test result | one rerun, never a second |
| Red on int | revert at once unless a green fix is minutes away; it returns as `revert: ...` with the fix |
| Head of the chain blocked over 20 min | the number goes to the next ready migration item |
| Item without migration, not wide | `direct_route.sh`, then `direct_merge.sh` when it says DIRECT |
| Batch opened | check Refs and Closes in its body; only the last branch of a package closes |
| Batch merged | after-merge complete, dev only; smoke test; publish the pages |
| Item merged | `wt_reap.sh`; keep the worktrees `4439-pay`, `main`, `train-wt`, `renum-wt` |
| Disk under 14 GB | `disk_clean.sh`, no new worktrees, tell Coordinator1 |

At the start and in the middle of the day: `bash ~/.claude/lead-tools/git_tidy.sh`, the only packing git gets.

## Changing the machinery
- Only what Coordinator1 hands over, or a fault fix that is reported afterwards. Dry run first.
- Never edit a running script in place: copy, change, `bash -n`, `mv`. Restart the queue only while it sleeps.
- Three machinery reds in three hours: no change in the next three hours.

## Never
Production deploys, SQL on a hosted database by hand, force pushes to shared refs, `git gc`, moving refs that another session's permission system refused.

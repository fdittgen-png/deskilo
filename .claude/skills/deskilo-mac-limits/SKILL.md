---
name: deskilo-mac-limits
description: Keep the 16 GB development Mac from running out of memory or disk while DesKilo sessions work - the shared memory budget, what may run, what is forbidden, what to do when memory or disk is short or after a kernel panic. Use before any job over 1 GB, on exit code 75 or 99, on a "low on memory" stop, when disk is under 18 GB, and after a crash.
---
# Memory and disk of the development Mac

Four kernel panics in one hour came from git repacking by itself, several times at once. Memory and disk come before speed.

## Look
```bash
python3 ~/.claude/lane-tools/ram.py check    # silent = in order; one line per problem
python3 ~/.claude/lane-tools/ram.py status   # who holds what, who waits, what is free
```

## Rules
- One budget of 7 GB for the heavy jobs of all sessions. `analyze.sh`, `tests.sh`, `check.sh`, `preview.sh`, `db.py`, `rules.py` and the test guard book by themselves and wait. The budget is not raised to go faster.
- Any other job over 1 GB: `python3 ~/.claude/lane-tools/ram.py run NAME MB -- COMMAND`, for example `ram.py run build_runner 3000 -- dart run build_runner build`.
- Never: `git gc`, `git repack`, `git maintenance`, bare `flutter test`, bare `dart analyze`, local Android builds, loops that ask GitHub.
- Automatic git maintenance stays off (`maintenance.auto=false`, `gc.auto=0`). Only the Lead packs, at the start and in the middle of the day, with `git_tidy.sh`.
- A waiting job is normal. Never start a second copy, never stop another session's job.
- Stop a program only by the process id you started, never by a pattern (`pkill`, `killall`): on 29 December 2026 `pkill -f 'sleep 60' -P 1` read `-P` and `1` as patterns too and ended two other sessions.

| Exit | Meaning |
|---|---|
| 75 | no room, or stopped for the others: no verdict, run it again later |
| 99 | it grew without bound: read the last line, look for a loop |

## Disk
| Free | Do |
|---|---|
| under 18 GB | the Lead runs `wt_reap.sh` and `disk_clean.sh` |
| under 14 GB | no new worktree, no long local run |

At most 3 worktrees per lane; one goes when its item has merged and it is clean. Nothing with uncommitted or unpushed work is removed.

## Memory is short now
1. `ram.py status`: which job is young and large? Stop only your own.
2. Start nothing new; let the tests go to CI (`check.sh` does it by itself).
3. Idle sessions with a long context: the owner may close one. Dev4 stays off.

## After a panic
Read `processByPid` in `/Library/Logs/DiagnosticReports/panic-full-*.panic`: it names the program and its parent. Do not guess. Then `ram.py check`, the Lead's two programs one minute apart, the sessions one after the other.

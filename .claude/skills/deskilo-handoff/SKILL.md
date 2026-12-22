---
name: deskilo-handoff
description: Save the state of a DesKilo session so that a restart, a /compact or a reboot loses nothing - push the work, write the handoff file, and say what the owner has to type. Use before a restart or reboot, when a context is over 150k tokens, at the end of a day, and when the owner says they will restart a session.
---
# Handoff

1. Push everything: each worktree with commits to `refs/wip/BRANCH`; uncommitted work is committed first. Nothing stays only on the disk.
2. Let background commands finish or note what they wait for. The merge queue and the autopilot keep running over a session restart; only a reboot ends them.
3. Rewrite the top block of your handoff file (do not append another one). `session_start.sh` prints its first 60 lines, so everything that matters stands there:

| Session | File in the memory folder |
|---|---|
| Coordinator1 | `handoff-coordinator1.md` |
| Dev1 | `handoff-lead-dev1-2026-12-19.md` |
| Dev2 | `handoff-lane-c-2026-12-19-reboot.md` |
| Dev3 | `handoff-a7-4051-walks.md` |
| Dev4 | `handoff-b5-2026-12-19.md` |

```text
STATE date time
In work: item, branch, sha, worktree, run id, next step
Handed in: item, sha, number
Next: packages in order
Decisions that hold: one line each
Open: what waits for whom
Restart: background commands and crons to start again
```
4. Facts only, no history: what git, the issue or a log already says stays there. A private finding is noted here, never in a public text.
5. Say in one line that the session can be restarted, and what to type afterwards: `/deskilo-coordinator`, `/deskilo-lead` or `/deskilo-lane Dev2`.

Reboot: the sessions stop first, then the Mac. Start again with Coordinator1, then Dev1, then the lanes, each after the one before has finished its start.

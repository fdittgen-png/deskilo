# Session skills: after a restart, start here

This page is the one to open after a restart. It holds the line to type in each session and says which skill does what. How the sessions work together is in the [delivery pipeline](Delivery-Pipeline). To start such a team in another repository, use the [first prompt for a team of agents](Agent-Team-Prompt). To work without the Mac, from the Claude app, or to come back from there: [Two ways of working](Two-Ways-of-Working).

## After a restart: one line per window

Start the windows in this order, each in the root checkout. Let one finish its start before you open the next.

| Order | Session | Type |
|---|---|---|
| 1 | Coordinator | `/deskilo-coordinator` |
| 2 | Lead (Dev1) | `/deskilo-lead` |
| 3 | Developer Dev2 | `/deskilo-lane Dev2` |
| 4 | Developer Dev3 | `/deskilo-lane Dev3` |
| only when memory allows | Developer Dev4 | `/deskilo-lane Dev4` |

Each session then reads memory, disk, queue, worktrees and its handoff note in one call and goes on where it stopped. It answers with one line: what it works on and what comes next.

If a session does not know the command, type this instead, with its own name:

> You are Dev3. Read .claude/skills/deskilo-lane/SKILL.md on the newest int branch and do its start.

The merge queue and the autopilot keep running when a window closes. Only a restart of the machine ends them; the Lead starts them again.

## Before you close, compact or reboot

1. Type `/deskilo-handoff` in the window. The session pushes its work, writes its state into its handoff note and says when it can go.
2. To free a long conversation, type `/compact` afterwards. The session goes on by itself; if it does not, type its line from the table above.
3. Before a reboot do this in every window, the Coordinator last.

## What to type when

| You want | Type, in the Coordinator's window unless noted |
|---|---|
| To know how it goes, or decide something | just ask |
| The process measured, and one improvement | `/deskilo-efficiency-cycle` |
| The machine is slow, or short of memory or disk | `/deskilo-mac-limits` |
| A red run looked at | `/deskilo-red-run RUN_ID` |
| A session saved | `/deskilo-handoff`, in its own window |

Questions and decisions go through the Coordinator. The other sessions do not need to be asked one by one. A permission question that opens in a window is answered in that window.

## The skills

### For running the sessions

| Skill | What it does |
|---|---|
| [`deskilo-coordinator`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-coordinator/SKILL.md) | Starts the Coordinator: state, watchers, order of work, decisions, second reds, reports |
| [`deskilo-lead`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-lead/SKILL.md) | Starts the Lead: merge queue, batches, after-merge, routing of reds, cleaning up |
| [`deskilo-lane`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-lane/SKILL.md) | Starts an implementing session: package, agent brief, review, one check, hand-in |
| [`deskilo-red-run`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-red-run/SKILL.md) | Reads every failure at once, tells a red from a missing verdict, gets to green with one more run |
| [`deskilo-mac-limits`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-mac-limits/SKILL.md) | The shared memory budget, the disk limits, what never runs, what to do after a crash |
| [`deskilo-efficiency-cycle`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-efficiency-cycle/SKILL.md) | Measures every three hours, names the biggest loss, changes at most one thing |
| [`deskilo-handoff`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-handoff/SKILL.md) | Saves a session so that a restart loses nothing |

### For the work itself

| Skill | When |
|---|---|
| [`deskilo-ship-feature`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-ship-feature/SKILL.md) | Any issue: feature flag, code rules, checks |
| [`deskilo-supabase-migration`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-supabase-migration/SKILL.md) | Any SQL: migration, function, policy, database test |
| [`deskilo-forms`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-forms/SKILL.md) | Any form |
| [`deskilo-reports`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-reports/SKILL.md) | Anything printed |
| [`deskilo-documentation`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-documentation/SKILL.md) | Guides, help, screenshots |
| [`deskilo-widget-test-gotchas`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-widget-test-gotchas/SKILL.md) | A widget test fails and the code is right |

A session loads a skill by itself when the work matches. Typing its name with a slash forces it.

## What the skills hold to

- **Memory and disk come before speed.** One shared budget for all heavy jobs on the machine.
- **One check per item.** While writing, only the tests of the files in hand.
- **Two agents per lane at most**, and one reply is one script.
- **State lives in the refs and in the handoff note**, never only in a conversation.
- **A missing verdict is not a red**, and a green counts for one commit only.
- **The second red goes to the Coordinator.**
- **At most one change of the process at a time**, measured before the next.

## Where they live, and how to change them

The skills are in the repository under `.claude/skills`, the start script in `tool/factory/lane/session_start.sh`. A change goes through an ordinary item and the merge queue. The handoff notes are on the development machine and are not public.

This page is kept in `docs/wiki/Session-Skills.md` and copied to the wiki after each merge.

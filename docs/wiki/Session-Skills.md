# Session skills: start, resume and run a development session

This page is the one to open after a restart. It holds the lines to paste into each session and says which skill does what. How the sessions work together is in the [delivery pipeline](Delivery-Pipeline).

## After a restart: paste one line

Start the sessions in this order, each in the root checkout, and let one finish its start before the next. Paste the line as the first message:

| Session | Line |
|---|---|
| Coordinator | `/deskilo-session Coordinator1` |
| Lead | `/deskilo-session Dev1` |
| Lane C | `/deskilo-session Dev2` |
| Lane a7 | `/deskilo-session Dev3` |
| Lane b5, only when it is used | `/deskilo-session Dev4` |

If a session does not know the command, paste this instead, with its own name:

> You are Dev3. Read .claude/skills/deskilo-session/SKILL.md in the newest int branch and do its section 1 for the profile Dev3.

A session that started correctly answers with its item, its last commit and what it does next.

## Before you close or compact a session

Paste `/deskilo-session save`. The session pushes its work, writes its state into its handoff note and says when the window can be closed.

After a compaction, the profile line from the table above brings it back.

## The skills

### For running the sessions

| Skill | What it does | When |
|---|---|---|
| [`deskilo-session`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-session/SKILL.md) | Finds the profile, the handoff note and the real state, and saves them again. Says who decides what. | Start, resume, save |
| [`deskilo-lane-item`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-lane-item/SKILL.md) | Takes one item through an agent to the merge: worktree, brief, review, one check, READY. | A lane takes its next item, or an agent reports |
| [`deskilo-red-run`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-red-run/SKILL.md) | Reads every failure at once, tells a red from a missing verdict, and gets to green with one more run. | A run is red, has no verdict, or an item is blocked |

### For the work itself

| Skill | When |
|---|---|
| [`deskilo-ship-feature`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-ship-feature/SKILL.md) | Any issue: feature flag, code rules, checks |
| [`deskilo-supabase-migration`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-supabase-migration/SKILL.md) | Any SQL: migration, function, policy, database test |
| [`deskilo-forms`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-forms/SKILL.md) | Any form |
| [`deskilo-reports`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-reports/SKILL.md) | Anything printed |
| [`deskilo-documentation`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-documentation/SKILL.md) | Guides, help, screenshots |
| [`deskilo-widget-test-gotchas`](https://github.com/fdittgen-png/deskilo/blob/master/.claude/skills/deskilo-widget-test-gotchas/SKILL.md) | A widget test fails and the code is right |

A session loads a skill by itself when the work matches. To force one, type its name with a slash, for example `/deskilo-red-run`.

## What to type when

| You want | Type |
|---|---|
| A session to continue after a restart | `/deskilo-session <name>` |
| To close or compact a window | `/deskilo-session save` |
| A lane to take an issue | `/deskilo-lane-item #<issue>` |
| A red run looked at | `/deskilo-red-run <run id>` |

Questions and decisions go to the Coordinator, who passes them on. The other sessions do not need to be asked one by one.

## What the skills hold to

- **One check per item.** While writing, only the tests of the files in hand.
- **Two agents per lane at most**, and one shared memory budget for all heavy jobs on the machine.
- **State lives in the refs and in the handoff note**, never only in a conversation.
- **A missing verdict is not a red**, and a green counts for one commit only.
- **The second red goes to the Coordinator.**

## Where they live, and how to change them

The skills are in the repository under `.claude/skills`, so every session gets the version of its checkout. A change goes through an ordinary item and the merge queue. The profiles and the handoff notes are on the development machine and are not public.

This page is kept in `docs/wiki/Session-Skills.md` and mirrored here.

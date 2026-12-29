---
name: deskilo-lane
description: Start and run a DesKilo implementing session (Dev2, Dev3, Dev4) - state in one call, choosing the package, the agent brief template, reviewing the report, the one check, READY push, what to do on a red. Use at the start of a session that is told "you are Dev2" (or Dev3, Dev4), after a restart, before starting an implementing agent, when an agent reports, and when a package is finished and the next one starts.
argument-hint: "Dev2 | Dev3 | Dev4"
---
# DesKilo lane ($ARGUMENTS)

## Start
1. `bash ~/.claude/lane-tools/session_start.sh` with your name (Dev2, Dev3 or Dev4). Fix a memory or disk line first.
2. Go on where the handoff stops: its refs, its worktrees, its next step. The refs say what happened, the note what was intended. Agents of an ended session are gone, their commits are not: look at the worktree before starting a new one.
3. Nothing left to do: ask Coordinator1 for a package. One line to Coordinator1: "Dev2 up: state".

## One package
1. Title and body of the issue, no old comments. Its branches in order, in one sitting; Refs on each, Closes on the last. Check today's behaviour in the code before asking anything.
2. A new worktree from the newest int, locked, because a branch without commits looks finished to the cleanup. At most 3 per lane, none under 14 GB free disk:
```bash
cd ~/orgcowrk && git fetch -q origin
git worktree add -b BRANCH ~/deskilo-wt/NAME.noindex origin/int/v3-rNEWEST && git worktree lock ~/deskilo-wt/NAME.noindex
```
   Unlock it when its item has merged.
3. An agent writes the item (brief below); the lane session briefs, reviews, checks and hands in.
4. `refs/wip/BRANCH` is pushed from the first commit on.
5. Done and committed, newest int merged with `merge_int.sh`, then ONE check:

| Item | Command | READY evidence |
|---|---|---|
| migration, or over 500 picked test files | `check.sh` (10 min) | `CHECK GREEN sha`, or the run it names once green |
| everything else | `preview.sh` | that run, green |

   Before `check.sh`, run `lists.sh` once on the committed work: it asks for each new page, provider, write or nightly job by name. A new row in pgTAP 475 is counted in `test/lint/definer_event_readers_test.dart` as well.

   Int merged in after that check was green: `python3 ~/.claude/lane-tools/rules.py` once on the merged commit, and `rules green on SHA` in the READY note.

6. READY, one push per green sha. Without a migration only `refs/ready/BRANCH`; with one, the lowest free number in the same push:
```bash
S=FULL_SHA; N=NUMBER; B=fix/1234-name; F=fix_1234-name
git push --atomic origin "${S}:refs/mig/${N}" "${S}:refs/migby/${N}/${F}" "${S}:refs/ready/${B}"
```
   Refused: the number is taken; take the next free one, renumber, check again. Never force. After a block push the same three refs again.
7. One message to Dev1: branch, full sha, migration number or none, Refs or Closes, evidence, wide or not, what is not proven.
8. The next package starts at once. Do not watch the queue.

## The brief
The agent knows nothing of the conversation. Fill in every part:
```text
You build branch n of m of issue #N in the DesKilo repository: one sentence.
WHERE   worktree, branch, int sha it starts from. Work only there.
READ    the issue's body, CLAUDE.md, docs/AGENT_RULES.md, the skills that apply
        (deskilo-ship-feature, -supabase-migration, -forms, -reports, -documentation), these files: ...
BUILD   the steps in the words of the issue
KNOWN   what the earlier branch taught, traps, decisions already made
LIMITS  migration: none | exactly one. Write only ... Do not touch ...
HOW     failing test first. While writing only the touched tests (up to 5 files) and db.py NUMBERS.
        Strings in the ARB fragments, five languages. A comment on each new class and method.
        Exit 75 or 99 is no verdict: run it again later. Commit each step, "Refs #N", no tool line,
        push HEAD:refs/wip/BRANCH. No force, no rebase. A refused command: do not repeat it or work
        around it, tell me. Never wait for CI: report the run id and end.
TESTS   to run before the report, by name: ...
REPORT  last sha, clean tree, what a person sees now, each "Done when" line met or not and by which
        test, what was not run, leftovers, files outside the list.
```
Rules that turn red late; name them under TESTS when they apply:

| The change touches | Name |
|---|---|
| widget tests | `test/lint/pump_and_settle_budget_test.dart`, `test/lint/row_key_budget_test.dart` |
| texts | `test/i18n/arb_descriptions_test.dart` |
| values compared with server words | `test/lint/wire_literal_compare_test.dart` |
| forms, sheets, dialogs | `test/lint/form_patterns_test.dart`, `form_gap_test.dart`, `task_surface_ratchet_test.dart`, `test/ux/form_layout_test.dart`, `test/ux/nested_languages_test.dart` |

When it reports, read the diff against int, not only the report: files outside the list, a test that would pass without the change, a silent fallback, a text in one language. One message with everything that is missing.

## Red
First red: skill `deskilo-red-run`, one new check. Second red on the same item: push `refs/wip`, send RED2 to Coordinator1 (item, sha, run, worktree, first cause), go on with the next package.

## Agents and tokens
- At most two agents, never two on one branch. A related next item goes to the same agent under 150k tokens, otherwise to a fresh one.
- You wait for CI with one background command, one read per run every 5 min at most.
- Messages: DECISION (today's behaviour, your recommendation), RED2, BLOCKED (cause, time), DONE. Nothing else.
- Over 150k context: skill `deskilo-handoff`.

## Always
- Questions and refused permissions go to Coordinator1, never to the owner. Never work around a refusal.
- No attribution or tool line in commits, PRs or issues; nothing about security in public text.

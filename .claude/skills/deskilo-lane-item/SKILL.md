---
name: deskilo-lane-item
description: Take one DesKilo item through an implementing agent to the merge — cutting the issue into branches, the locked worktree, the agent brief template, reviewing the report and the diff, the single check, the READY push, the message to the Lead and the cleanup. Trigger when a lane session (Dev2 to Dev4) takes its next issue or branch, before starting an implementing agent, when an agent reports back, and before a READY push. For writing the code itself use deskilo-ship-feature.
---
# One item, from brief to merge

The lane session does not write the item. It briefs one agent, reviews the work, runs one
check and hands in. How the code is written: `deskilo-ship-feature`; SQL:
`deskilo-supabase-migration`; a red: `deskilo-red-run`.

## 1. Before the brief

1. Read the issue's body in full; the comments are history, corrections included. Check that no
   ref, worktree or claim already holds it, and `git log origin/master --grep '#N'`.
2. Cut only at a migration, at a decision, or above about 1,500 lines. One agent, one branch.
3. List the files the item writes. Another open branch writes one of them: wait, or name the
   files the agent must leave alone. A decision is missing: ask before the agent starts, with
   today's behaviour and your recommendation.
4. Worktree from the newest int, locked, because a branch without commits looks finished to the
   cleanup:
   ```bash
   cd ~/orgcowrk && git fetch -q origin
   git worktree add -b <branch> ~/deskilo-wt/<name> origin/int/v3-r<newest>
   git worktree lock ~/deskilo-wt/<name>
   cd ~/deskilo-wt/<name> && python3 scripts/worktree_prepare.py --resolve
   ```
   At most three worktrees per lane, none new under 14 GB of free disk.

## 2. The brief

The agent knows nothing of the conversation. Fill in every part:

```text
You build <branch n of m> of issue #N in the DesKilo repository: <one sentence>.

WHERE   Worktree <path>, branch <name>, from int at <sha>, packages resolved. Work only there.
READ    The issue's body (gh issue view N --json body -q .body), CLAUDE.md, docs/AGENT_RULES.md,
        the skills <ship-feature, forms, migration, test gotchas: only those that apply>,
        and these files: <paths>.
BUILD   <the steps, in the words of the issue; the issue decides>
KNOWN   <what the earlier branch taught, traps, decisions already made and by whom>
LIMITS  Migration: <none; stop and tell me | exactly one>. Write only <files>. Do not touch <files>.
HOW     The failing test first, and seen failing for the right reason. Texts in the ARB fragments
        in five languages. A doc comment on each new or changed class and method.
        Tests with ~/.claude/lane-tools/tests.sh, the analyzer with analyze.sh, generated files
        with regen.sh, SQL with db.py. Exit 75 or 99 is no verdict: once more, in smaller groups.
        No check.sh, no preview.sh, no CI run, no READY: the lane session does that once.
        Commit each finished step, "Refs #N", no tool line; then
        git push origin HEAD:refs/wip/<branch>. No force, no rebase.
        A refused command: do not repeat it, do not work around it, tell me.
BEFORE THE REPORT  These tests, by name: <new and changed ones, the rules this kind of change trips>
REPORT  Last sha and a clean tree. What a person sees now. Each "Done when" line: met or not, by
        which test. Every test command with its exit code. What was not run. Doubts, leftovers,
        files outside the list.
```

Rules that often turn red late, so name them in the brief when they apply:

| The change touches | Name these |
|---|---|
| widget tests | `test/lint/pump_and_settle_budget_test.dart`, `test/lint/row_key_budget_test.dart` |
| texts | `test/i18n/arb_descriptions_test.dart` |
| values compared with server words | `test/lint/wire_literal_compare_test.dart` |
| forms, sheets, dialogs | `test/lint/form_patterns_test.dart`, `test/lint/form_gap_test.dart`, `test/lint/task_surface_ratchet_test.dart`, `test/ux/form_layout_test.dart`, `test/ux/nested_languages_test.dart` |

A related next branch goes to the same agent while it is under 150k tokens, otherwise to a new one.

## 3. When the agent reports

1. Read the diff against int, not only the report. Look for the issue's "Done when" lines, files
   outside the list, a test that would pass without the change, a silent fallback, a text that
   exists in one language.
2. Something is missing: one message to the same agent with everything, not one message per finding.
3. What the report leaves open is named in the hand-in. A gap is never written down as proven.

## 4. One check, then READY

1. Merge the newest int with `zsh ~/.claude/lane-tools/merge_int.sh`, then `regen.sh`; commit.
2. A `shard/` folder left by a test run: move it out of the worktree.
3. On the committed head, ONE of:
   - a migration, or more than 500 picked test files: `bash ~/.claude/lane-tools/check.sh`;
   - everything else: `bash ~/.claude/lane-tools/preview.sh`.
   Evidence is `CHECK GREEN <sha>`, or a green CI run on exactly this sha. A new commit needs new
   evidence.
4. A script that needs two database sessions (a race) runs in CI before READY.
5. The commit that finishes the issue says `Closes #N`, every other one `Refs #N`.
6. READY, once per green head:
   ```bash
   git push origin HEAD:refs/ready/<branch>
   ```
   With a migration, the number and READY go in one atomic push: `deskilo-supabase-migration`.
7. Delete the item's own `lane/pv-…` branches.

The message to Dev1:

```text
READY <branch> at <full sha>, on int <sha>, <no migration | migration N>. <Refs|Closes> #N.
Evidence on this sha: <CHECK GREEN | run id, result>.
<WIDE, and why, if it is.> Worktree <name>: <can go after the merge | keep>.
```

## 5. While it merges

- Save the state (`deskilo-session` §2) and start the next item. Do not watch the queue.
- Merged means: the sha is an ancestor of int. Only then does the next branch of the issue start
  from it.
- A leftover becomes a new, narrow issue. A merged item is not reviewed again.

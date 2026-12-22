---
name: deskilo-red-run
description: Read a red, a missing verdict or a blocked item in DesKilo and get it green with one more run — red.py instead of logs, the exit codes of check.sh, tests.sh and ram.py, finding every failure at once, telling the item's fault from int's or the machine's, and what to do at the second red. Trigger when a lint preview, database preview, merge run, batch or local check ends red, with exit 4, 6, 75 or 99, with CHECK IN CI or NO VERDICT, or when an item stands blocked.
---
# A red, once

The goal is one more run, not three. So: every failure first, then the causes, then one fix.

## 1. Is it a red at all?

| Answer | Meaning | Do |
|---|---|---|
| exit 0, `CHECK GREEN <sha>` | green for this sha only | READY |
| exit 1 | red | §2 |
| exit 2 | wrong use, or uncommitted work | read the line, call it again |
| exit 4 | generated files or snapshots were written | look at them, commit, run again |
| exit 6, `CHECK IN CI` | the tests run in CI, the run id is printed | its green is the evidence |
| exit 75, `NO VERDICT` | no memory, or stopped for others | later again; never a red |
| exit 99 | a run grew without bound | smaller groups once; again 99: find the file that grows |
| `NO DATABASE VERDICT` | the SQL was not proven here | a green database preview |
| run cancelled | a newer run of the same branch replaced it | read the newer one |

## 2. Collect everything

1. Wait until the run has ended. A part still open hides the second half.
2. CI: `python3 ~/.claude/lane-tools/red.py <run id>` (`--long` for more of each message). Never a
   cut log: a cut line once hid the ninth of nine failures.
3. Local check: every `^RED` line of its output, not the last lines.
4. Write the list down: test, message, suspected cause. Several tests often share one cause.

## 3. Whose red is it?

- **The item's:** the test reads something the item changed. Usual case; go to §4.
- **int's:** the same test is red on int without the item. Tell Dev1 with test and int sha; do not
  repair it inside the item.
- **Order or numbers:** a migration number taken, a stale snapshot, a file two branches wrote.
  Merge int with `merge_int.sh`, run `regen.sh`, commit. A lower number that merged needs no redo.
- **The machine's or the network's:** a time limit, a download. One rerun with the reason named. The
  same failure twice is not the network.

Do not guess between them: run the failing test alone, on the item and, if needed, on int.

## 4. Fix all, prove locally, run once

1. Fix the cause. Never raise a budget, skip a test or widen an allowed list to get green. A list
   that only shrinks gets smaller, and an entry needs its written reason.
2. Run the failing tests with `tests.sh`, and the tests of what the fix touched. SQL: `db.py` with
   the numbers of the pgTAP files.
3. Commit, then the item's one check again. READY is pushed once per fix, only on green.
4. A test that is red only in CI: look for time zone, the business day, file order, a missing
   resolved package, or a folder the local run left behind.

Widget tests with a cause outside the code: `deskilo-widget-test-gotchas`.

## 5. The second red

The second red on one item, or two reds with one cause, goes to the Coordinator:

```text
RED2 <branch> #N, run <id>. First red: <cause, fix>. Now: <failing tests>. Cause: <known | suspected>.
Worktree <path>, head <sha>.
```

Then stop working on that item until the answer, and go on with the other one.

An item that only stands blocked for 20 minutes: `BLOCKED <branch>: <cause>, <ETA>`.

## 6. Afterwards

One question: which cheaper check would have shown it? If it is a rule test, name it in the next
brief (`deskilo-lane-item` §2). If it is a new trap, add it to the skill that covers the subject,
in the same item.

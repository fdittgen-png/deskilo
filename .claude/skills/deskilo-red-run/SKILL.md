---
name: deskilo-red-run
description: Find the cause of a red DesKilo check, preview, merge run or batch and fix it in one go - exit codes and missing verdicts, first red in the lane, second red with the Coordinator, runner failures, a red on int. Use whenever a CI run or local check is red or ends with exit 2, 4, 6, 75 or 99, an item is blocked, or the same item turns red twice.
argument-hint: "run id"
---
# A red run $ARGUMENTS

Goal: one more run, not three.

## Is it a red?
| Answer | Meaning | Do |
|---|---|---|
| `CHECK GREEN sha` | green for this sha only | READY |
| exit 2 | wrong use, or uncommitted work | read the line, call it again |
| exit 4 | snapshots or generated files were written | look at them, commit, run again |
| exit 6, `CHECK IN CI` | the tests run in CI | that run, once green, is the evidence |
| exit 75, `NO VERDICT` | no memory, or stopped for others | later again |
| exit 99 | a run grew without bound | smaller groups once, then look for the file that grows |
| `NO DATABASE VERDICT` | the SQL was not proven here | a green database preview |
| run cancelled | a newer run replaced it | read the newer one |

## Then
1. Wait until the run has ended, then `python3 ~/.claude/lane-tools/red.py RUN` (`--long` for more of each message). It lists every failing test, gate and SQL error. Never cut a log instead. A local check: every line that starts with RED.
2. Name the kind:

| Kind | Sign | Do |
|---|---|---|
| No verdict | runner lost, time limit, download, no failing test | one rerun; the same again is not the network |
| Deadlock at the start | `deadlock detected` while the migrations are applied, no test has run | the start repeats itself once; red after that: read both processes in the log group of the step, then Coordinator1 |
| The item | failing tests touch what it changed | fix |
| Old expectation | a test states the former value | change the test only if the new behaviour is the wanted one |
| The base | same failure on int without the item | revert the culprit on int, tell its lane |
| Moved base | int moved during the push or the run | merge int, one new check |
| Machinery | script or workflow error | Lead; Coordinator1 when it repeats |

3. Fix everything the list names in one commit, look for the same mistake elsewhere in the item, run exactly those tests here. Never raise a budget, skip a test or widen an allowed list to get green. Then one new check, one READY.

## Second red on the same item (Coordinator1)
1. Read both reds. State the root cause in one sentence before changing anything. If the second red existed at the first one, ask why nobody saw it.
2. Give it to a fresh agent with that sentence, the worktree, the files, both failing lists and the check, or fix it yourself when it is small.
3. Third red: ship the green core and move an optional part into the open package that writes that code.
4. Afterwards: would a cheaper or earlier check, a rule or a tool have caught it? At most one change, dry run first, one line in the efficiency log.

## Step back
Three reds in three hours, or two with one cause: stop routing, group by cause, one pragmatic fix. Three machinery reds: no machinery change in the next three hours.

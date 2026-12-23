---
name: deskilo-efficiency-cycle
description: The Coordinator's 3-hour measurement of the DesKilo pipeline - merged items, reds by cause, waits, token cost per item, CI minutes, memory and disk - and at most one improvement. Use when the 3-hour cron fires, when asked to improve efficiency or to analyze the process, and before changing any script, workflow or rule.
---
# Efficiency cycle (Coordinator1)

## Measure, one script
```bash
python3 -I ~/.claude/lead-tools/trend.py 6 3 --log
python3 ~/.claude/lead-tools/ci_efficiency.py 3
tail -40 ~/.claude/lead-tools/ram_log.tsv
tail -5 ~/.claude/lead-tools/efficiency_log_2026-12-18.md
python3 -I ~/.claude/lead-tools/red_master.py
bash ~/.claude/lead-tools/tmp_tidy.sh
```

`red_master.py` names every workflow that is red on master: each has an issue or an owner by the end of the round. `tmp_tidy.sh` removes what stopped runs left in the temporary folder and prints the free disk.

## Read, in this order
1. Memory and disk: lowest free memory, jobs that waited, free disk. A problem here ends the search for speed.
2. Median wait from READY to merged, and merged items. Under 35 min is good.
3. Reds per item, by cause: item, old expectation, base, moved base, machinery, runner.
4. Tokens per merged item. The cost is context size times replies: sessions over 150k are the first suspect.
5. The slowest job of each kind of run; a runner wait over 3 min means repeated work.

Name the ONE biggest loss with its number.

## Change at most one thing
- None while a freeze holds (three machinery reds in a window), and none before the last change was measured over a full window.
- Test the assumption against past runs first: would the change have missed a red that was real? Never win time by dropping a test.
- Copy, change, `bash -n`, dry run, `mv`; keep a backup with a date. Queue scripts go to the Lead as `FILE.new`.
- A change of the CI is described in `docs/wiki/CI-and-Automation.md` in the same item. A changed lane tool goes back into the repository with `bash tool/factory/mirror.sh`.
- Adjust a change that disappoints before throwing it away.

## Write
One dated line in `efficiency_log_2026-12-18.md`: figures against the window before, reds by cause, biggest loss, the change with its way back, what to measure next. To the owner only what changed for them.

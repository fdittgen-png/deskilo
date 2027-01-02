# Delivery pipeline: Coordinator, Lead, lanes and batches

This page is the operating manual for how DesKilo's parallel development sessions turn issues into merged, published changes. It is written so that any session can be restarted at any time and carry on without loss. It describes the process as run since 23 December 2026; [what proved itself](#what-proved-itself-since-18-december-2026) holds the measurements behind it.

- To start such a team for another repository: [the first prompt for a team of agents](Agent-Team-Prompt).
- To bring this team back after a restart: [Session skills](Session-Skills).
- The other way to run a team, from the Claude app with cloud machines instead of the Mac, and how to change over: [Two ways of working](Two-Ways-of-Working).
- The general method: [AI project architecture](AI-Project-Architecture). The required checks: [CI and automation](CI-and-Automation).

## The roles

| Role | Who | Owns |
|---|---|---|
| **Owner** | the project's human owner | Priorities, desk walks (lists of issues found by using the app), product decisions that change meaning, spending, access rights, destructive database changes, production, board flashing. Talks only to the Coordinator. |
| **Coordinator** | one session | The order of work, the packages, every question a lane has, design decisions the owner delegated, an item that turned red twice, the memory and disk of the machine, and the measurement every three hours. Builds items of its own beside that. |
| **Lead** | one session (Dev1) | The machinery: the merge queue, the batches, routing every red to its owner, the steps after a merge, tidying the shared clone twice a day. |
| **Lanes** | two implementing sessions (Dev2, Dev3), a third one only while memory allows | One package each, with at most two helpers, each in its own worktree: code, tests, docs, Demo, setup; one check; one READY push. |

The Coordinator decides design questions within the owner's delegation and records each decision on its issue. Only decisions that change what the product means, that cost money or that destroy data go to the owner.

## The flow

```mermaid
flowchart LR
  I["Package in the queue"] --> B["Brief, worktree, failing test"]
  B --> W["Code + docs. After each commit: analyzer, rules, named tests"]
  W --> Q["Newest int merged in, then one check"]
  Q --> R["READY push with its evidence"]
  R --> T["Merge run on int + item, up to three on top of each other"]
  T -->|green| N["int/v3-rN moves"]
  T -->|red| W
  N --> P["Autopilot: batch PR, the whole suite in CI"]
  P -.-> X["Browser walk of the batch, and its database tests on a later day: nothing waits for them"]
  P -->|green| M["Squash merge: issues close, migrations to dev, Pages publish"]
  P -->|red| F["Lead routes the red to its owner"]
  F --> W
  M --> P2["The next batch fills"]
```

### 1. The queue

- The body of one queue issue is the only plan. Each package in it says: the outcome, the facts checked in the code (file and line), what to read first, the steps, what is decided, when it is done, when to stop, and which files and contracts it writes. Two packages that write the same ones never run side by side.
- What can start now is not read from the plan: `python3 tool/factory/lane/issue_queue.py --next` lists the packages without an open blocker, in the order of the queue, with who has begun which. `--why` and a number names what a package waits for. Without an option the same script says where a brief, the blockers on GitHub and the queue contradict each other: a package that comes after another one and is not blocked by it, a brief with a gap, an open package that the queue does not list and a closed one that it still does, a path that is gone, two packages that could start now and write the same file. `--fix` sets the missing blockers and changes nothing else. Whoever writes a new package runs it once.
- Fixes come before features, and the branch that closes an issue goes before the one that only prepares it. An item is a whole issue or area, never a slice of one, unless a migration or a decision splits it.
- Before a package is planned, its issue is compared with the code. What is already done is closed with the evidence.
- A new finding becomes a step of an open package. A new issue is opened only with the Coordinator's agreement, so that the count of open issues falls.
- When a lane finishes, it takes the next package at once; a lane never waits idle. If its item is blocked, it works on its second one.
- An owner-confirmed design for a larger feature is split into steps; each step ships whole: server, app, setup, menu entry, Demo, guide in five languages.

### 2. A lane's item

1. The session writes a brief: goal, exact files, what is decided, the first failing test, what must not be touched, when to stop. A fresh helper gets a short prompt that names it.
2. Work happens in an isolated worktree from the newest int branch. A failing test comes first.
3. After each commit, in this order and each only when the one before is clean: `analyze.sh` on the changed files, `rules.py`, then the tests that are named (`tests.sh` for more than five files). Every step is pushed to `refs/wip/<branch>`.
4. A migration and its pgTAP files run on the development machine's own database while they are written (`db.py`, seconds), which also writes the contract, policies and function files to commit. No session runs SQL on a hosted database.
5. The session that wrote the brief reads the whole difference once.
6. When the item is done, merge the newest int, read what came in with it that touches the item's pages, and run **one** check on the result:
   - an item with a migration, or one with more than 500 picked test files (*wide*): `check.sh` on the development machine, six to nine minutes. The source rules and the analyzer come first, and a red one ends it after three to five. When the machine is busy, the command sends its tests to CI itself (`CHECK IN CI`) and names the run, whose green answer is the same evidence;
   - every other item: `preview.sh`, the cheap looks here and then one run in CI.
7. A red answer names everything it found; `red.py RUN` shows each failure of a run with its cause in one answer. Fix all of it, then ask once more. Exit 75 (no memory free), exit 99 (stopped by the guard) and a cancelled run are no verdict: run again, repair nothing.
8. READY is a push to `refs/ready/<branch>` with a note: what it does, the evidence (`CHECK GREEN <sha>`, with `database green here` for a migration, or the lint preview's run id), Closes or Refs. A finished check is not repeated because int has moved since; the merge run decides.

What each command runs is in [CI and automation](CI-and-Automation#local-preparation-and-maintenance).

### 3. Migration numbers

A lane works with a provisional number. It claims the real one, the lowest free, in the same atomic push as READY (`refs/mig/<n>` beside `refs/ready/<branch>`). If the push is refused, another item took the number: take the next one and push again. A blocked item gives its number back, so the items behind it go on.

### 4. Integration: the merge queue

A background script watches the READY refs and needs no session. It looks for a change every 30 seconds.

- Nearly every item gets a merge run: the full quality run on the tree of int plus the item. Only an item without a migration, without a change under `packages/` and with at most 500 picked test files may merge on its green preview alone.
- The database part and the app's tests run side by side. Items with migrations enter in number order. While the run of the next number goes on, its successors run together on top of it, so a row of up to three green items lands at once.
- The merge run decides. A lower number that merges meanwhile asks nobody to repeat a check; only a red contract or snapshot step does.
- There is no review per item; an epic gets one review at its close. The issue closes when the batch reaches master.
- "Newest" is the highest-numbered int branch: a batch PR may have opened since the lane started.

### 5. The batch pipeline: the autopilot

A background script runs the pipeline without waiting for anyone:

1. It opens a batch PR (`milestone/v3-rN`) from the filled int branch after ten items, 150 minutes after the first one, or after 45 minutes in which nothing is on its way, and starts `int/v3-r(N+1)` at the same sha for later READYs.
2. It starts the browser walk of the batch beside it: the real app, built from the batch, on made-up data. Nothing waits for the walk; its red goes to the owner of the page. `day_batch.sh` runs the database tests of the batch as if it were 45 days later, so a test that holds only until a certain day is named while its batch is open; nothing waits for it either. Beside it `batch_generated.sh` runs every generator on the batch and names a generated file that is out of date; it commits nothing.
3. It watches the PR until every check on its head finishes, and squash-merges at the checked head. If master moved meanwhile, `take_master.sh` first merges it into the batch and the batch into the next one, and the checks run again: a batch is merged only when its checks ran with the newest master in it. Until version 4 it does not wait for the installer jobs of macOS and Windows once every other check has passed and the walk of the batch is green; an installer job that failed still stops the merge. The issues of the batch close.
4. It runs the after-merge steps: the batch's migrations go to the dev project in number order, Pages publish when that server then has the database version the app on master asks for (if not, the log says `WEB APP NOT PUBLISHED` with both versions, and the other steps go on), the batch's branches are deleted, the next int branch is bridged onto master, and it takes the refreshed data dictionary if it already holds something.
5. If a job only hit its time limit or a fault of its runner, it reruns that job once and writes down which words of the log said so. If an after-merge step stays undone after three tries, it names the step and goes on collecting; the next merge into master waits until the Lead has looked and removed `autopilot_incomplete`. A real red waits for a new commit; a failed merge or a migration that cannot be applied stops it. The Lead routes the red to its owner, puts the fix on the PR head, and starts the autopilot again at the same batch if it had stopped.

A batch exists because the whole suite then runs once for ten items instead of once for each. A small batch costs the same run, so it waits a little for company, but never long.

The batch gate before a PR is deliberately small: the generators, stale-base guard, edge functions, analyze, parity, i18n and the whole `test/lint`, plus the test folders that two or more lanes touched in that batch. CI runs the whole suite and the database replay; running it locally as well held the machine's test slot for over an hour per batch.

### 6. A red

- First read, then act: the failing test, and what came onto int since the item's base. Then the lane gets one message with the cause and the way to repair it. Nobody reruns a red run to see whether it goes away.
- A red on int is reverted at once, unless its fix is there within 15 minutes. The item returns with its fix.
- The second red on the same item goes to the Coordinator, who fixes it and then asks what would have caught it earlier: a cheaper check, a rule, a tool.
- Two reds with the same cause within three hours: the cause is removed, not the symptom. Three reds of the machinery itself: nothing in the machinery changes until the next measurement.
- A red of a batch goes to its owner as a priority. The fix is built on the batch's own int branch, pushed onto the PR head, and merged into the next int as well. Before that push the Lead runs analyze and code_health on it (about one minute).
- A failure that predates the batch, such as a test that depends on dev's own data, gets its own issue and owner; it never blocks the batch silently.

### 7. After a merge

- Changed edge functions go to the dev project only with the owner's permission. Never production.
- The Lead smoke-tests the published app in a browser on a test space. On the way it judges the pages passed for UX: efficient (fewest clicks, right defaults), intuitive (labels, order, obvious next step), reactive (no blank waits, nothing stretched or cut at desk widths). It writes down each finding with the page, width, what is seen and what is expected, and routes it to the lane that owns the area.
- A browser automation tool can mislead: on the Flutter web canvas, its mouse wheel scrolls nothing. Do not file a scrolling fault from it.
- Lanes remove the worktrees of merged items at once.

## What proved itself since 18 December 2026

From Friday 18 December the pipeline was measured every three hours, and each round changed at most one thing.

| Day | Steps merged | Failed merge attempts | First merge run to merge | Tokens per step | Issues closed | Opened |
|---|---|---|---|---|---|---|
| Fri 18 | 24 | 25 % | 52 min | not measured | 22 | 1 |
| Sat 19 | 57 | 39 % | 138 min | 5.1 million | 60 | 43 |
| Sun 20 | 38 | 14 % | 43 min | 5.3 million | 45 | 38 |
| Mon 21 | 43 | 10 % | 35 min | 5.6 million | 29 | 23 |
| Tue 22 | 79 | 13 % | 54 min | 4.5 million | 128 | 92 |
| Wed 23, until 23:16 | 68 | 14 % | 20 min | 4.9 million | 35 | 9 |

Times are medians, days and hours are Paris time. Tokens count all sessions and helpers as input tokens: one read from the cache counts a tenth, one written by the model five. On Tuesday the backlog was put in order: 90 of the 128 were closed by hand, because they were done already or went into a larger package.

### What saved most

| What | Before | After |
|---|---|---|
| The merge queue looks for a change every 30 seconds and tests up to three items on top of each other (together with the next two rows) | 138 minutes from the first merge run to the merge (Saturday) | 20 minutes (Wednesday) |
| Database part and app tests run side by side in the merge run | 46 to 55 minutes for an item with a migration | 27 to 32 minutes |
| The merge run decides; no check is repeated because a lower number merged | 40 to 45 minutes of a lane, each time | none |
| The database runs on the development machine (`db.py`) | one CI run for each attempt | all migrations in 20 seconds, all pgTAP files in under 3 minutes; 38 of 39 red database commits of a day show here |
| The source rules run as plain Dart programs (`rules.py`) | 12 of 23 previews in three hours were red, about 15 minutes each | 270 of 319 rule files answer here in about two minutes |
| The slowest jobs of CI were split and sorted | database preview 10.5, lint preview 18.5, database job 19.9 minutes | 6.3, 8.2 and 8.6 minutes |
| One memory budget for all heavy jobs, git's automatic maintenance off | the machine restarted four times on 22 December | not once since |
| The test guard leaves a run a fifth of room to grow | 87 stopped runs in 15 hours | 2 in 2 hours |
| Each batch is walked in a browser beside its checks | a broken step was seen by the walk of the night | seen 5 hours earlier, and nothing waits |
| Watchers wake a session only when there is something to do | three needless wakes an hour, each reads about 200,000 tokens again | none of these |

### What the sessions name

Asked on 23 December what helped and what cost most, the Lead and the two implementing sessions answered:

**It helped**

- A brief that is complete before the work starts, with exact files, limits and decisions, and then the session's own reading of the difference: on one item it found three faults that green tests had not shown.
- One command that names every failure of a red run with its cause: three reds were found in one reading and repaired in one round.
- The database and the rules on the own machine, before CI is asked at all.
- Waiting for events, and reading the cause before anything runs again.

**It cost**

- Two branches that are green alone and red together: about an hour for the item. So the newest int is merged directly before the last check, and what came in is read, not only merged.
- Rules that ran only at the end: eleven red rule files at once and 40 minutes of repair. So they run after each commit.
- Widget tests started before the analyzer was clean: one compile error cost over four minutes.
- A test that was known but not run here, for example for a setting outside its generated block: 10 to 15 minutes of CI each time.
- Too few machines in CI: on Wednesday evening one job in four waited more than three minutes for one.
- A batch of three items, which waited 51 minutes and still took a whole run.

### What was tried and dropped

- Testing only the difference to the last green run: it would have saved 4 percent of the machines.
- Accepting an older green commit through a rule of its own: not used once in 15 hours.
- A second preview after a green one: it found nothing in 26 of 26 cases, because the merge run tests the result anyway. Small additions since the green run are now proved on the development machine.
- A review of every item: an epic gets one at its end.
- A fourth implementing session: with two of them, the Coordinator and the Lead, some job already waits for memory most of the time.

## Shared machine resources

- **Memory.** All heavy jobs of all sessions share one budget of 7 GB on the machine's 16 (`ram.py`). Each tool books its share and waits until there is room; any other job over 1 GB runs as `ram.py run NAME MB -- COMMAND`. A hook refuses a bare `flutter test` or `dart analyze`. The guard stops a run that grows past its share.
- **Git.** The automatic maintenance of the shared clone is off. Every fetch could start it, and several at once used up the memory. The Lead tidies the clone twice a day while nothing else runs.
- **Disk.** Worktrees and build output fill the disk fast. A worktree goes as soon as its item is merged. Below 15 GB of free disk, cleaning up comes before anything else.
- **CI machines.** About 20 run at the same time for all sessions together. A run that nobody needs any more is cancelled, and a run that a later one repeats is not started.

## Setting up the factory

The factory is one development machine running four agent sessions, plus GitHub CI and a dev Supabase project. Setting it up from scratch takes these steps.

### 1. The machine

- macOS with at least 16 GB of memory and about 40 GB of free disk. Every worktree costs about 0.7 GB, plus its build output.
- Flutter and Dart at the versions in `pubspec.yaml`, `deno`, the Supabase CLI, `gh` (signed in to the repository), `git` and `python3`.
- The repository cloned once as the **root checkout** (for example `~/orgcowrk`), kept detached at master and never used for work. Worktrees for items go in a sibling folder (for example `~/deskilo-wt/<item>`).
- In that checkout, git's automatic maintenance off, because every fetch can start it and several at once use up the memory: `git config maintenance.auto false && git config gc.auto 0`.
- One clean worktree for the Lead's after-merge steps (`~/deskilo-wt/main`).
- `supabase link` to the **dev** project, the only database the factory ever writes to. Production is out of reach of every session.

### 2. The tools

The machine tools are in the repository under [`tool/factory`](https://github.com/fdittgen-png/deskilo/tree/master/tool/factory), and its README lists what each one is. The merge queue is the exception: its script runs on the development machine only, and section 4 above holds its rules. Install them into the user's agent folder:

```bash
mkdir -p ~/.claude/hooks ~/.claude/lane-tools ~/.claude/lead-tools
cp tool/factory/hooks/* ~/.claude/hooks/
cp -R tool/factory/lane/*  ~/.claude/lane-tools/
cp tool/factory/lead/*  ~/.claude/lead-tools/
chmod +x ~/.claude/hooks/*.sh ~/.claude/lane-tools/*.sh ~/.claude/lead-tools/*.sh
```

Register the test guard as a PreToolUse hook on Bash in the user settings (`~/.claude/settings.json`), so no session can run a bare `flutter test`:

```json
"hooks": { "PreToolUse": [ { "matcher": "Bash", "hooks": [
  { "type": "command", "command": "python3 \"$HOME/.claude/hooks/require_guarded_flutter_test.py\"", "timeout": 5 } ] } ] }
```

### 3. The sessions

Start the sessions in the root checkout, one after the other. Each loads its role from a skill of the repository:

| Order | Session | Type |
|---|---|---|
| 1 | Coordinator | `/deskilo-coordinator` |
| 2 | Lead (Dev1) | `/deskilo-lead` |
| 3 | First lane | `/deskilo-lane Dev2` |
| 4 | Second lane | `/deskilo-lane Dev3` |

- Sessions talk through cross-session messages, and there are four kinds: an assignment, a question with a proposed answer, a decision, a result with its evidence. Say once in each window that the Coordinator speaks for you; a permission question is still answered by you, in the window where it opens.
- A lane has no fixed area. The Coordinator hands out packages so that no two sessions write the same files.
- Permissions: a lane pushes its own branches only. The merge queue integrates into `int/v3-r*`; opening and merging batch PRs and applying migrations to dev are the Lead's scripts. A session's permission settings may refuse a push to an int branch; that is intended.

### 4. The first batch

1. The Lead creates the first integration branch at master: `git push origin origin/master:refs/heads/int/v3-r1`, and starts the merge queue in the background.
2. Lanes base their worktrees on it and send READYs. The merge queue integrates each one.
3. The Lead starts the autopilot at batch 1 in the background: `bash ~/.claude/lead-tools/autopilot.sh 1`. From then on the batches open and merge by themselves.
4. The Coordinator measures every three hours (`/deskilo-efficiency-cycle`): items merged, issues closed and opened, reds by cause, waiting times, tokens per item, lowest memory and disk. It names the biggest loss and changes at most one thing, tried on past runs first and judged in the next round.

### 5. What the owner gives the factory

- The right to decide design questions within the product's direction, with each decision recorded on its issue.
- The desk-walk lists: issues found by using the app, which the Coordinator turns into packages.
- Decisions that only the owner can make: product meaning, spending, access rights, destructive DDL, production, edge functions on the dev project, hardware.

## Restarting a session

One line per window brings a session back: see [Session skills](Session-Skills). The session then reads memory, disk, queue, worktrees and its handoff note in one call (`tool/factory/lane/session_start.sh`) and goes on where it stopped. The merge queue and the autopilot run on their own; the Lead starts them again only when they are down.

A session that ends writes its handoff note first and pushes all its work, so nothing depends on a conversation.

## Rules that do not change

- No tool attribution in commits or PRs. Public text says what the system does; security findings stay private.
- Never `--admin`, never force-push to master, never rebase a shared branch.
- No migration is applied before its batch merges; destructive DDL needs the owner.
- Ratchets only fall. A file-length exception is recorded with its reason.
- Every user-facing string in five languages; every functionality behind a workspace feature; every page reachable from the menu; every form designed for the desk as well as the phone.

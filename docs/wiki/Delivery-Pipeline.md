# Delivery pipeline: Lead, lanes and batches

This page is the operating manual for how DesKilo's parallel development sessions turn issues into merged, published changes. It is written so that any session, the Lead or a lane, can be restarted at any time and carry on without loss. It describes the process as run since 22 December 2026. The general method behind it is in [AI project architecture](AI-Project-Architecture); the required checks are in [CI and automation](CI-and-Automation).

## The roles

| Role | Who | Owns |
|---|---|---|
| **Owner** | the project's human owner | Priorities, desk walks (lists of issues found by using the app), product decisions that change meaning, destructive database changes, production deploys, board flashing. |
| **Coordinator** | one session | Which lane does what (fixes before features), every question a lane has, design decisions the owner delegated, an item that turned red twice, and the efficiency of the whole process, the checks included. |
| **Lead** | one session | The machinery: the merge queue, the batches, routing every red to its owner, dev edge-function deploys after a merge, the smoke test of the published app. |
| **Lanes** | three implementing sessions, each owning areas | Up to two items side by side, each in its own worktree: code, tests, docs, Demo, setup; one check; one READY push. |

The Coordinator decides design questions within the owner's delegation and records each decision on its issue. Only decisions that change what the product means, or that destroy data, go to the owner.

## The flow

```mermaid
flowchart LR
  I["Issue in a lane's queue"] --> W["Lane worktree: code + tests + docs"]
  W --> Q["One check: local or preview"]
  Q --> R["READY push"]
  R -->|"no migration, not wide"| N["Merged into the newest int/v3-rN"]
  R -->|"migration or wide"| T["Merge run on int + item"]
  T -->|green| N
  T -->|red| W
  N --> P["Autopilot: batch PR, CI"]
  P -->|green| M["Squash merge, migrations to dev, Pages publish"]
  P -->|red| F["Lead routes the red to its owner"]
  F --> W
  M --> S["Lead smoke test on the published app"]
  M --> P2["Autopilot opens the next batch PR at once"]
```

### 1. The queue

- The body of one queue issue is the only plan. Each package in it says which files and contracts it writes; two packages that write the same ones never run side by side.
- Fixes come before features. An item is a whole issue or area, never a slice of one, unless a migration or a decision splits it.
- When a lane finishes, it takes the next package at once; a lane never waits idle. If its item is blocked, it works on its second one.
- An owner-confirmed design for a larger feature is split into steps; each step ships whole: server, app, setup, menu entry, Demo, guide in five languages.

### 2. A lane's item

1. Work in an isolated worktree from the newest int branch.
2. While working, run only the touched tests, through the test guard: up to five files at once, a longer list through `tests.sh`.
3. A migration and its pgTAP files run on the development machine's own database while they are written (`db.py`, seconds), which also writes the contract, policies and function files to commit. No session runs SQL on a hosted database.
4. When the item is done and committed, run **one** check:
   - an item with a migration, or one with more than 500 picked test files (*wide*): `check.sh` on the development machine, about six minutes. It gets a merge run later, so it needs no lint preview. When the machine is busy, the command sends its tests to CI itself (`CHECK IN CI`) and names the run, whose green answer is the same evidence;
   - every other item: `preview.sh`, one run in CI. Green merges without a merge run.
5. A red answer names everything it found. Fix all of it, then ask once more.
6. Merge the newest int **right before** the READY push, not each time it moves.
7. READY is a push to `refs/ready/<branch>` with a note: what it does, the evidence (`CHECK GREEN <sha>`, with `database green here` for a migration, or the lint preview's run id), Closes or Refs.

What each command runs is in [CI and automation](CI-and-Automation#local-preparation-and-maintenance).

### 3. Migration numbers

A lane works with a provisional number. It claims the real one, the lowest free, in the same atomic push as READY (`refs/mig/<n>` beside `refs/ready/<branch>`). If the push is refused, another item took the number: take the next one and push again. The queue closes gaps when a lower number drops out.

### 4. Integration: the merge queue

A background script watches the READY refs and needs no session:

- An item without a migration that is not wide merges into the newest `int/v3-rN` on its green preview.
- Every other item gets a merge run on the tree of int plus the item. Items with migrations enter in number order. While the run of the next number goes on, up to three of its successors run together on top of it, so a row of green items lands at once.
- Green merges and closes the item's issue. There is no review per item; an epic gets one review at its close.
- "Newest" is the highest-numbered int branch: a batch PR may have opened since the lane started.

### 5. The batch pipeline: the autopilot

A background script runs the pipeline without waiting for anyone:

1. It watches the open batch PR (`milestone/v3-rN`) until every required check finishes.
2. On green, it squash-merges at the checked head.
3. It runs the after-merge steps: the batch's migrations go to the dev project in number order, Pages publish, the batch's branches are deleted, and the next int branch is bridged onto master.
4. It immediately opens the next batch's PR from `int/v3-r(N+1)` if that holds anything, and starts `int/v3-r(N+2)` at the same sha for later READYs.
5. If a job only hit its time limit, it reruns that job once. On a real red, a failed merge or an incomplete after-merge, it stops and reports. The Lead routes the red to its owner, puts the fix on the PR head, and restarts the autopilot at the same batch.

**CI never sits idle.** There is no time box and no waiting for one more item: whenever no batch PR is open and int holds a green item, a PR opens.

The batch gate before a PR is deliberately small: the generators, stale-base guard, edge functions, analyze, parity, i18n and the whole `test/lint`, plus the test folders that two or more lanes touched in that batch. CI runs the whole suite and the database replay; running it locally as well held the machine's test slot for over an hour per batch.

### 6. A red

- The Lead reads the failing job's log, finds the owning item and sends it to that lane as a priority. A red fix for the batch on GitHub takes the test slot before any next-batch run.
- A red on int is reverted at once, unless its fix is minutes away. The item returns with its fix.
- The second red on the same item goes to the Coordinator, who fixes it and then asks what would have caught it earlier: a cheaper check, a rule, a tool.
- The fix is built on the batch's own int branch, pushed onto the PR head, and merged into the next int as well.
- Before pushing a fix onto an open PR, the Lead runs analyze and code_health on it (about one minute).
- A failure that predates the batch, such as a test that depends on dev's own data, gets its own issue and owner; it never blocks the batch silently.

### 7. After a merge

- The Lead deploys changed edge functions to the dev project and reports each deploy. Never production.
- The Lead smoke-tests the published app in a browser on a test space. On the way it judges the pages passed for UX: efficient (fewest clicks, right defaults), intuitive (labels, order, obvious next step), reactive (no blank waits, nothing stretched or cut at desk widths). It files each finding with the page, width, what is seen and what is expected, and routes it to the lane that owns the area.
- A browser automation tool can mislead: on the Flutter web canvas, its mouse wheel scrolls nothing. Do not file a scrolling fault from it.
- Lanes remove the worktrees of merged items; free disk below 10 GB closes the second test slot.

## Shared machine resources

- **The test slots.** All local Flutter tests run through one guard: a main slot, and a second slot for 1–30 test files that opens only while free memory is at least 70% and free disk at least 10 GB, and runs one file at a time.
- **Disk.** Worktrees and build output fill the disk fast. Remove a worktree as soon as its item is in a merged batch, and check free space in every efficiency check.

## Setting up the factory

The factory is one development machine running four agent sessions, plus GitHub CI and a dev Supabase project. Setting it up from scratch takes these steps.

### 1. The machine

- macOS with at least 16 GB of memory and about 40 GB of free disk. Every worktree costs about 0.6 GB, plus its build output.
- Flutter and Dart at the versions in `pubspec.yaml`, `deno`, the Supabase CLI, `gh` (signed in to the repository), `git` and `python3`.
- The repository cloned once as the **root checkout** (for example `~/orgcowrk`), kept detached at master and never used for work. Worktrees for items go in a sibling folder (for example `~/deskilo-wt/<item>`).
- One clean worktree for the Lead's after-merge steps (`~/deskilo-wt/main`).
- `supabase link` to the **dev** project, the only database the factory ever writes to. Production is out of reach of every session.

### 2. The tools

The machine tools are in the repository under [`tool/factory`](https://github.com/fdittgen-png/deskilo/tree/master/tool/factory), and its README lists what each one is. Install them into the user's agent folder:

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

Start four agent sessions in the root checkout, each with a stable name so the others can message it:

| Session | Name (example) | First prompt |
|---|---|---|
| Lead | `Lead` | "You are the Lead of the DesKilo factory. Read CLAUDE.md, docs/AGENT_RULES.md and docs/wiki/Delivery-Pipeline.md, then take over the queue." |
| Lane A | `orgcowrk-a7` | "You are lane A: sessions, booking, accounting. Read the same three, then ask the Lead for your item." |
| Lane B | `Esp32` | "You are lane B: till, devices, VAT, shell. Same start." |
| Lane C | `orgcowrk-33` | "You are lane C: billing, payments, settings, privacy, roles. Same start." |

- Sessions talk through cross-session messages. A lane on another machine can join through Remote Control, and then works in its own checkout with the same tools installed.
- The lanes' areas are a starting split, not a rule. The Lead moves items between lanes so that none waits and no two edit the same files.
- Permissions: a lane pushes its own branches only. Integrating into `int/v3-r*`, opening and merging batch PRs, applying migrations to dev and deploying dev edge functions are the Lead's. A session's permission settings may refuse a push to an int branch; that is intended.

### 4. The first batch

1. The Lead creates the first integration branch at master: `git push origin origin/master:refs/heads/int/v3-r1`.
2. Lanes base their worktrees on it and send READYs. The Lead integrates each one.
3. The Lead starts the autopilot at batch 1 in the background: `bash ~/.claude/lead-tools/autopilot.sh 1`. From then on, each batch PR opens as soon as int holds a green item and no PR is open, and merges itself on green.
4. A recurring "efficiency check" prompt to the Lead (every 10–20 minutes) keeps the loop honest. The check asks:
   - Is any lane idle or waiting?
   - Is CI idle while int holds items?
   - Is a red unrouted?
   - Is the autopilot still running?
   - Is free disk above 10 GB?

### 5. What the owner gives the factory

- A standing permission for the Lead to deploy edge functions to dev after a merge, and to decide design questions within the product's direction, recording each decision on its issue.
- The desk-walk lists: issues found by using the app, which the Lead splits across the lanes.
- Decisions that only the owner can make: product meaning, destructive DDL, production, hardware.

## Restarting a session

The line to paste into each session is on [Session skills](Session-Skills). What follows is what the sessions do then.

**The Lead**, after a restart or context compaction:

1. Read the project rules ([CLAUDE.md](https://github.com/fdittgen-png/deskilo/blob/master/CLAUDE.md), [AGENT_RULES.md](https://github.com/fdittgen-png/deskilo/blob/master/docs/AGENT_RULES.md)) and this page.
2. List the open batch PRs (`gh pr list --search 'head:milestone'`) and the int branches (`git ls-remote origin 'refs/heads/int/v3-r*'`).
3. Restart the autopilot at the open batch's number, or at the newest int's number if no PR is open: `bash ~/.claude/lead-tools/autopilot.sh <N>` in the background.
4. List the lane sessions and ask each for its current item and head. Re-issue the queue.

**A lane**, after a restart:

1. Read this page and the issue it holds.
2. Find its worktree and branch, merge the newest int, and continue from the last green step.
3. Send the Lead a status line: item, head, what is left.

## Rules that do not change

- No tool attribution in commits or PRs. Public text says what the system does; security findings stay private.
- Never `--admin`, never force-push to master, never rebase a shared branch.
- No migration is applied before its batch merges; destructive DDL needs the owner.
- Ratchets only fall. A file-length exception is recorded with its reason.
- Every user-facing string in five languages; every functionality behind a workspace feature; every page reachable from the menu; every form designed for the desk as well as the phone.

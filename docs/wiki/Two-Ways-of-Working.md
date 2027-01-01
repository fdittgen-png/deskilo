# Two ways of working: the Claude app and the Claude CLI

DesKilo is built by a team of agent sessions. There are two ways to run that team. Both work from the same list ([#3542](https://github.com/fdittgen-png/deskilo/issues/3542)), follow the same rules (`docs/AGENT_RULES.md`) and end on the same master. This page says how they differ, how each is started, and how to change from one to the other.

- **The CLI process:** four Claude CLI sessions in windows on the development Mac, with a merge queue and batches. It is described in the [delivery pipeline](Delivery-Pipeline) and stays valid as it is.
- **The app process:** one project in the Claude app. You write in its project chat, and it starts threads that work side by side on machines in the cloud. In use since 31 December 2026.

| I want to | Go to |
|---|---|
| start or go on with the app process | [Start the app process](#start-the-app-process) |
| start or go on with the CLI process | [Start the CLI process](#start-the-cli-process) |
| change from one to the other | [Change over](#change-over) |
| run both at once | [Both at once](#both-at-once) |

## At a glance

| | App process | CLI process |
|---|---|---|
| Needs | the Claude app or a browser, also on a phone; no computer has to stay on | the Mac, switched on, with four windows |
| You talk to | the project chat, or a thread directly | the Coordinator's window |
| Who works | the project chat hands out; up to three threads write code | Coordinator, Lead and two lanes |
| Where | one cloud machine for each thread: 4 processors, about 15 GB of memory | one Mac with 16 GB for all, shared by a memory budget |
| Way to master | one ordinary pull request for each piece, merged when its checks are green | READY push, merge queue, batch of about ten, one pull request for the batch |
| Number of a database file | the next one after master; only one thread at a time has one | claimed with the READY push (`refs/mig/N`) |
| Database files on the dev server | the owner runs them by hand | the script after each batch runs them |
| Publishing the web app | with the owner's yes, after the database files have run | the script after each batch |
| What is remembered | the project's memory and #3542 | handoff notes on the Mac and #3542 |
| Suits | working away from the Mac; repairs that should be on master soon | long rows of packages, many database files, publishing every few hours |

## What the numbers say

Measured on 1 January 2027, 16:50 Paris time. A step is one merged piece of an issue.

| | CLI process | App process |
|---|---|---|
| Measured | 25 December to 31 December, 12:10 (6.5 days) | 31 December, 18:43, to 1 January, 16:50 (22 hours) |
| Steps merged, for each day | 53 | 46 |
| The same in size points (S 1, M 2, L 3.5) | 44 | 45 |
| From the first check on GitHub to master, median | 150 minutes | 45 minutes |
| From the first commit to master, median | just under 4 hours | just under 4 hours |
| Machine time in CI for each step | 6.4 hours | 5.8 hours |
| Part of it in runs that were red or cancelled | 14 to 21 % | 28 % |
| Tokens for each step | 4.5 to 5.6 million (19 to 23 December) | about 6.7 million |

**In short:** the app process brings a finished piece to master sooner, because no queue and no batch stand in between. It builds about as much in a day. It does not save tokens: it used about a third more for each step.

Read the table with these limits:

- 22 hours are little. On single days from 18 to 23 December the CLI process reached between 24 and 79 steps. Measure again after a full week before you choose by these figures.
- The app process had small and medium issues only, no large one, and five of them had been begun on the Mac.
- Tokens are counted as in the [delivery pipeline](Delivery-Pipeline#what-proved-itself-since-18-december-2026): one read from the cache counts a tenth, one written by the model five, every other one. The figure of the app process holds its three threads and the project chat, each as its own counter showed it; whether that counter holds the helpers of a thread is not certain. At least eight pieces that were built but not merged yet are in the tokens and not in the steps; with them it would be about 5.6 million. For the CLI process there is no figure after 23 December.
- The app threads started many helpers in the first night and hardly any since. Fewer helpers and shorter conversations are the first thing to try.

To measure again: steps, hours and machine time come from GitHub. The tokens of each thread stand under **Usage** in the project's settings, those of the CLI sessions in the Coordinator's measurement (`/deskilo-efficiency-cycle`).

## Start the app process

### Once: set up the project

1. In the Claude app on a computer, or in the browser, open **Projects** in the Code section and create a project. Leave **Project coordinator** switched on. Add the repository `fdittgen-png/deskilo` under **Context**.
2. GitHub must be connected, and the Claude GitHub App installed on the repository, with the right to push.
3. **Project settings › Environment:** limited network access with the package managers allowed is enough for the toolchain, the tests and a full local database. The dev server and the published app cannot be reached from there; that is intended.
4. **Project settings › General › Project instructions:** paste this text.

```text
You build DesKilo, repository fdittgen-png/deskilo. Read CLAUDE.md, the first table of
docs/AGENT_RULES.md and docs/wiki/Two-Ways-of-Working.md before anything else.

WORK
- The only list is the body of issue #3542. What can start now, and who has begun what:
  python3 tool/factory/lane/issue_queue.py --next
- A thread takes one issue. It says so in a comment on that issue before the first line of
  code, and reads the newest comments there once more right before it begins.
- One thread keeps the table "who does what" in #3542. A thread that is through tells it in
  one line and takes the next row.
- At most three threads write code at a time. At most two pull requests are in the checks.
- No helpers unless I ask for them.

HAND IN
- The failing test first; then code, tests, Demo, setup, guide, five languages.
- One pull request to master for each piece. Before the push: newest master merged in, then
  rules.py, dart analyze on the whole project and the tests that are named; with a database
  file also db.py without a number.
- Squash merge when the three required checks are green on exactly that commit.
- Only one thread at a time has the next number for a database file, and every such file
  needs my yes before it is merged.
- Commits, issues and pull requests name no tool and not who asked. The repository is public:
  a security weakness is never described there.

ONLY ME
- Running database files and server functions, publishing, releases, real devices, settings of
  the repository, and what the product should mean. Ask once, with a recommendation and the
  exact command. Go on with everything that does not depend on it.

MEMORY
- What the next thread would have to ask again goes into the project's memory, one file for
  each subject: handing in, checks, database files not run yet, work that is held.
```

### Each time: one message in the project chat

To begin:

```text
Start building DesKilo. Read the memory and #3542. Start three threads: one for checks and
tooling, which also keeps the table "who does what" in #3542, and two that take the first free
rows. Each thread first runs "Prepare the machine" from docs/wiki/Two-Ways-of-Working.md.
Tell me in a few lines what runs, what comes next, and what only I can do.
```

To go on after a pause:

```text
Go on with DesKilo. Read the memory and #3542, look which threads and pull requests are open,
finish those first, then start what is free. Tell me what only I can do.
```

To stop for a while:

```text
Pause DesKilo. Merge what is green. Every thread pushes what it has, writes on its issue where
it stands and what is left, and updates #3542 and the memory. Tell me when nothing is unsaved.
```

These texts put into words how the process has run since 31 December. They have not been tried on an empty project yet; correct them here when something is missing.

### Prepare the machine

Every thread gets a fresh machine with the repository and without Flutter. In the repository's folder this block installs the pinned tools and the checks of [`tool/factory`](https://github.com/fdittgen-png/deskilo/tree/master/tool/factory). It reads every version from the repository and takes about two minutes.

```bash
set -e
T=~/cloud-tools; L=~/.claude/lane-tools; mkdir -p $T/bin $L/pg/pglite
F=$(cat .flutter-version)
D=$(sed -n 's/.*deno-version: *//p' .github/actions/deno/action.yml)
P=$(sed -n 's/.*pglite` \([0-9.]*[0-9]\).*/\1/p' tool/factory/README.md)
curl -fsSL https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$F-stable.tar.xz | tar -xJ -C $T
git config --global --add safe.directory $T/flutter
curl -fsSLo $T/deno.zip https://github.com/denoland/deno/releases/download/v$D/deno-x86_64-unknown-linux-gnu.zip
unzip -qo $T/deno.zip -d $T/bin
cp -R tool/factory/lane/. $L/
curl -fsSL https://registry.npmjs.org/@electric-sql/pglite/-/pglite-$P.tgz | tar -xz --strip-components=1 -C $L/pg/pglite
# The checks ask two commands of macOS for free memory. These two answer on Linux.
cat > $T/bin/vm_stat <<'END'
#!/bin/sh
awk '/^MemFree/{f=$2}/^(Active|Inactive)\(file\)/{c+=$2}END{printf "page size of 4096 bytes\nPages free: %d.\nFile-backed pages: %d.\nPages purgeable: 0.\n",f/4,c/4}' /proc/meminfo
END
cat > $T/bin/memory_pressure <<'END'
#!/bin/sh
awk '/^MemTotal/{t=$2}/^MemAvailable/{a=$2}END{printf "System-wide memory free percentage: %d%%\n",100*a/t}' /proc/meminfo
END
chmod +x $T/bin/*
ln -sf $T/bin/* $T/flutter/bin/flutter $T/flutter/bin/dart /usr/local/bin/
flutter pub get --enforce-lockfile
python3 scripts/worktree_prepare.py --resolve
```

### The checks on a cloud machine

| Check | Command | Takes |
|---|---|---|
| The source rules | `python3 ~/.claude/lane-tools/rules.py` | 5 minutes |
| The database while writing | `python3 ~/.claude/lane-tools/db.py 456` (numbers of the test files) | under a minute |
| The whole database suite | `python3 ~/.claude/lane-tools/db.py` | 20 to 30 minutes |
| The analyzer | `dart analyze` | 4 to 6 minutes; needs 8 GB, so nothing else beside it |
| Tests | `flutter test -j 2 FILES` | 5 GB; two such runs fit beside each other, three do not |
| A real database | `dockerd &`, then `SUPABASE_INTERNAL_IMAGE_REGISTRY=docker.io supabase db start` | 3 minutes |

- `tests.sh`, `check.sh` and `preview.sh` belong to the Mac. In the cloud the pull request's own checks take their place, about 30 minutes each time.
- Never a plain `git fetch origin`: it loads hundreds of branches. Use `git fetch --no-tags --depth=30 origin +refs/heads/master:refs/remotes/origin/master`.
- The machine is paused when a thread ends its turn, and can be gone later. What is not pushed can be lost.
- Hooks and permission rules in the repository's `.claude/settings.json` do not apply there.

### From a row to master

1. The thread claims its row and reads the newest comments once more. On 1 January two threads built the same repair for over half an hour, because their claims crossed.
2. It works on its own branch, with an ordinary pull request. A piece that has to wait stays a draft, and its database file gets its real number only when it is merged.
3. Directly before the last check it takes in the newest master and runs the source rules again. Two pull requests can each be green and break a counting rule together.
4. It merges when the three required checks are green, deletes nothing of others, and says in #3542 what is left.
5. A piece with a database file goes on with [what only the owner can do](#what-only-the-owner-can-do).

### What only the owner can do

Without the sessions on the Mac nobody applies database files. The owner runs them there by hand, from a checkout that is used for nothing else:

```bash
git -C ~/orgcowrk worktree add --detach ~/deskilo-run origin/master   # once
git -C ~/deskilo-run fetch origin master && git -C ~/deskilo-run checkout --detach FETCH_HEAD
supabase db query --linked --project-ref REF --file ~/deskilo-run/supabase/migrations/NNNN_name.sql
supabase functions deploy NAME --project-ref REF --workdir ~/deskilo-run
```

- First see that there is a backup of the day. Then one file after the other, in the order of the numbers. A file that stops has changed nothing.
- The Android app is built from master every day from 17:00 Paris time on, the web app when somebody starts it. Both expect the newest database. So the files run before that, or the merge waits until the day's build has begun.
- Afterwards a thread writes down how far it went, in the next pull request: `dart run tool/record_applied_migrations.dart --through NNNN`.

The owner also decides what changes the meaning of the product, costs money, or touches access, releases, devices and the repository's settings.

## Start the CLI process

On the Mac that is set up already, one line for each window, in this order, each in the root checkout:

| Order | Window | Type |
|---|---|---|
| 1 | Coordinator | `/deskilo-coordinator` |
| 2 | Lead | `/deskilo-lead` |
| 3 | first lane | `/deskilo-lane Dev2` |
| 4 | second lane | `/deskilo-lane Dev3` |

What each line does, and what to type before you close or restart: [Session skills](Session-Skills). A new machine from nothing: [Setting up the factory](Delivery-Pipeline#setting-up-the-factory). Another repository: [the first prompt for a team of agents](Agent-Team-Prompt).

## Change over

Nothing is lost in a change, because both keep their state on GitHub: the list and its table in #3542, begun work as a pull request or under `refs/wip/`, comments on the issues.

### From the app to the CLI

1. Write the pause text from above into the project chat and wait for the answer that nothing is unsaved.
2. Run the database files that are on master and not on the dev server yet. The script after a batch runs only the files of its own batch.
3. Bring the root checkout to the newest master, before the first window opens. Changes of its own hold it back without a word, and then old skills and old scripts run:

```bash
git -C ~/orgcowrk status --short        # must be empty; else: git -C ~/orgcowrk stash -u, and stash pop at the end
OLD=$(git -C ~/orgcowrk rev-parse HEAD)
git -C ~/orgcowrk fetch origin && git -C ~/orgcowrk checkout --detach origin/master
git -C ~/orgcowrk diff --stat $OLD HEAD -- tool/factory   # copy each file named here to ~/.claude/lane-tools, lead-tools or hooks
```

4. Start the four windows. Say to the Lead: *Master has moved without us. Bring the open int branch onto the newest master before the first READY.* An int branch without items is opened anew at master ([The first batch](Delivery-Pipeline#4-the-first-batch)); one with items takes master in first. Only then does the lowest free number come out right.

### From the CLI to the app

1. Let the open batch reach master. No `refs/ready` and no `refs/mig` may be left: `git ls-remote origin 'refs/ready/*' 'refs/mig/*'` answers nothing.
2. Type `/deskilo-handoff` in every window, the Coordinator last. Then the Lead stops the merge queue and the autopilot.
3. Write on the issue of each begun piece what is left. Its branch under `refs/wip/` is where a thread goes on.
4. Write the text to begin, or to go on, into the project chat.

## Both at once

This has not been tried yet. The rules follow from how the two number and merge, and they are strict on purpose:

- **One issue, one owner.** Whoever begins says so on the issue first. `issue_queue.py --next` shows a claim to both sides once there is a branch under `refs/wip/` or a pull request with the issue's number. Give each side whole rows of #3542, never two issues that write the same files.
- **Database files on one side only,** best the CLI, which also applies them. The app threads do not see numbers that lanes have claimed, and the lanes do not see those of the app before it is merged.
- **The app merges between two batches.** When something else reached master during a batch, the script after it stops and asks. The Lead looks at `git log` and starts it again with `ALLOW_OTHER=1`.
- **One side keeps the table in #3542.** Name it there.

## Sources

How a project in the Claude app is made and what it can do changes often: [Projects](https://code.claude.com/docs/en/claude-projects) in the documentation of the maker. This page is kept in `docs/wiki/Two-Ways-of-Working.md` and mirrored to the wiki.

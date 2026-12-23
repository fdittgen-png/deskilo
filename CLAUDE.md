# DesKilo — read this first

Binding rules for humans and agents live in `docs/AGENT_RULES.md` (hard
rules, coding, feature-flag lifetime, testing, git, the configurator, reports,
identity form, one-branch-at-a-time). Its first table says what to read for
which change: `docs/AGENT_RULES.md#what-you-change-what-to-read`. Read the first
row and the row of your change, not the whole file. This file indexes the skills
and execution entry points.

## Project skills (`.claude/skills/`)

| Skill | Use it when |
|---|---|
| `deskilo-coordinator` | the Coordinator session starts, resumes or decides what a session does next |
| `deskilo-lead` | the Lead session (Dev1) starts, or the queue or a batch needs a hand |
| `deskilo-lane` | an implementing session (`/deskilo-lane Dev2`) starts or takes its next package: agent brief, one check, READY |
| `deskilo-red-run` | a run is red, has no verdict (exit 4, 6, 75, 99), or an item is blocked |
| `deskilo-mac-limits` | a job over 1 GB, memory or disk is short, after a crash of the machine |
| `deskilo-efficiency-cycle` | the 3-hour measurement, and before changing a script, workflow or rule of the process |
| `deskilo-handoff` | before a restart, a `/compact` or a reboot, or a context over 150k tokens |
| `deskilo-ship-feature` | starting ANY issue: claim → worktree → flag ritual → local gates (suite lock) → docs → push refs/ready (the check's evidence in the READY note); the merge queue trains it and autopilot batches it |
| `deskilo-supabase-migration` | a migration, RPC, policy or pgTAP file: number at the atomic READY push, db.py on this machine (replay, pgTAP, writes contract, policies and functions), then check.sh |
| `deskilo-widget-test-gotchas` | a widget test fails for a reason that is not the code |
| `deskilo-reports` | anything printed: kinds, placeholders, layouts, the CLI, the letter standard |
| `deskilo-forms` | any form: the scaffold (sheet, dialog, wizard, screen), the form kit, domain-first validation, the form checklist and ratchets |
| `deskilo-documentation` | the guides, the help anchors, the screenshot pipeline: anything under `docs/wiki`, `assets/help` or a help symbol |
| `project-evolution-playbook` | the project-agnostic method, for OTHER repos only |

Global skills that also apply: `git-pr-workflow`, `flutter-dart-best-practices`,
`dart-flutter-mcp`, the platform deployment skills.

Which issue to take next: [#3542](https://github.com/fdittgen-png/deskilo/issues/3542) (the one queue: priorities, lanes, standards). Read the selected issue, its later corrections and the current claims.

Ready, Done, closure (`Refs` vs `Closes`) and the glossary: `docs/AGENT_RULES.md#ready-done-and-closure`.

## Execution loop

Read #3542 and the selected leaf before choosing work, and again after a handoff
or context compaction. Check actual branches and `.agent-work` claims. Keep at
most two coding workstreams and one owner per shared producer/consumer contract.
Do not repeat delivered checkpoints or substitute easier breadth without recording
the exact blocker and return condition in the existing queue.

After creating your worktree, run `python3 scripts/worktree_prepare.py`.
`--resolve` explicitly initializes root and independent packages; no shared Pub
workspace is created. For database work choose `--require-database` or
`--database-ci` and name the actual fixture/run evidence. Tool readiness is not
test success. Do not silently narrow analysis to hide unresolved packages.

Before pushing: preflight `--list`, only implicated generators, then analyze,
lint and affected tests on the resulting tree. Preserve original exits and review
generated edits. Do not run the full preflight/build_runner on a shared worktree
by default, and never reset another contributor's edits to make setup pass.
A clean preflight is not proof of full CI acceptance.

Finish code + actual consumer + success/refusal/recovery tests. If behavior is
done and only evidence is missing, obtain the evidence without rewriting code.
Close a leaf when its own scoped acceptance is verified; parent scope alone is
not a closure blocker. Keep release/operator gates separate. Record the next
outcome in #3542. Do not deploy or change permissions automatically.

An issue waiting on "owner review" of something you produced is yours to
decide: post the reasoned decision on the issue, then implement and commit.
Never leave useful work uncommitted; remove merged worktrees; branch, merge
and conflict rules: `docs/AGENT_RULES.md#decide-commit-never-park-owner-2026-10-25`.

## Focused context and skill checks

For a targeted source export or structural skill validation, use the pinned
project package documented in [tool/devtools/README.md](tool/devtools/README.md).
Choose the forms, MCP or delivery scope; review the export and its provenance
before sharing it. Skill fixture checks are not agent-performance benchmarks.
Check the existing packages under `tool/` before adding another utility. These
optional commands supplement the execution loop; they do not replace its gates.

## Non-negotiables in one breath

Push every few commits, never leave work unpushed (`docs/AGENT_RULES.md` hard rule 0). One registry-touching branch at a time. Harness a migration before you apply it.
Every user-facing string in ARB ×5. Every functionality behind a `WorkspaceFeature`. No hardcoded business value — configuration with a UI point (`docs/AGENT_RULES.md`).
Every parameter has its point in the configurator, in the same PR. Before READY one check on the committed work: `check.sh` with a
migration, `preview.sh` otherwise (`docs/AGENT_RULES.md`, "Before a push") — the full suite runs in CI only. Never format whole directories. Never use the `alpha1`
track — `alpha` is the closed test the testers are enrolled in, and the train ships to it.

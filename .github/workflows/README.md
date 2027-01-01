# Workflow naming convention (#1033)

GitHub sorts the **Actions** sidebar alphabetically by workflow name. With
fourteen workflows that only reads well if the name itself carries the
grouping, so every workflow here is named:

```
<Group> · <what it does, sentence case>
```

The convention is the one Sparkilo settled on; keeping the two projects
identical means one habit covers both sidebars.

## The six groups

Ordered by when you care about them, which is also how they cluster in the
sidebar:

| Group | Meaning | Who triggers it |
| --- | --- | --- |
| `CI` | gates a PR or a push to master | automatic |
| `Nightly` | scheduled health checks | cron |
| `Release` | ships a build to users | cron or maintainer |
| `Publish` | pushes non-app artefacts — site, listings, data | cron or maintainer |
| `Status` | read-only queries; changes nothing | maintainer |
| `Tools` | manual maintenance utilities | maintainer |

DesKilo's first `Nightly` workflow is the journey latency benchmark
(#1456): it gates nothing on a pull request and exists to show a trend.
`CI · Quality report` also runs on a nightly cron, but it is a `CI`
workflow: it gates a pull request, and the schedule is only there because
the schema can break from underneath us when a Supabase platform image
changes.

**Retrying `CI · Quality report` (#2639).** Every artifact it uploads is named
`<name>-attempt-<run_attempt>` and every download names its current-attempt
artifact exactly, because the shard reader requires the plan and all three
shard envelopes to share one run attempt. The supported recovery for an
unchanged candidate is ONE whole-workflow rerun (`gh run rerun RUN_ID`, no
`--failed`/`--job`): it keeps the source and event and produces a complete
attempt. A partial rerun fails closed (missing or mismatched shards), it does
not fall back to an earlier attempt. Changed code or workflow is a new normal
candidate; rerunning an old run runs its old workflow. A deterministic failure
is fixed, not rerun.

**Bundled test files and train runs.** Each test shard runs through
`scripts/test_shard_run.sh`: the files that may share an isolate run in a few
generated entrypoints under `build/test_bundles/` (`tool/test_bundles.dart`
lists every file it leaves alone, and why), and the stream is read back as one
suite per file. A red bundled file runs again alone in the same job and that
run is the verdict; a file red only when bundled is annotated `BUNDLE LEAK`, a
test to fix, not a failure of the change. The nightly, and a dispatch with
`bundle=off`, run every file alone. A dispatch on `train/*` or `check/*` runs
the shards without coverage (`TEST_COVERAGE=off`): its coverage rows read
`not_measured`, which the report accepts on such a run only. Pull requests (the
batch PR) and master keep coverage and the 65% gate; a batch below a floor
names its train members from the `[queue: …]` subjects.

## What is here today

| Name | File | What it is for |
| --- | --- | --- |
| CI · Quality report | `quality.yml` | **the gate every PR waits on**: l10n, analyze, the suite with coverage in six shards (#2600; the required context aggregates them), then nine disciplines as one table in the run summary — including the migration replay and the pgTAP suite. Its first job keeps the name `analyze · l10n gate · test · coverage`, because that name is master's required status check |
| CI · Workflow security report | `workflow-security.yml` | offline workflow/composite/Dependabot audit on relevant pull requests or manual dispatch; findings are reported, execution and input errors fail |
| CI · Dictionary refresh | `dictionary-refresh.yml` | after a merge to master, regenerates `docs/database/dictionary.json` and its renderings from the migration replay and keeps one auto-merging pull request, so a migration PR pays no CI round for the data dictionary (#2088) |
| CI · Android boot check | `android-boot.yml` | installs the shrunk release APK on an emulator and proves it stays alive |
| CI · F-Droid no-GMS audit | `fdroid-foss.yml` | proves the libre flavour carries no Google dependency |
| CI · Till firmware | `till-firmware.yml` | on a change to the till terminal firmware or to any file its checks read (the fixtures and tools its host tests run, held by `test/tool/firmware_change_classifier_test.dart`), and called by `Release · Till firmware` with its pinned SHA: the host tests of its rules and of its screens in five languages, its generated texts, both board images (E32R40T, ideaspark) built with the pinned ESP-IDF 5.3.1, kept as an artifact for 30 days; the board itself is qualified on the bench (#4474) |
| CI · E-invoice validators | `einvoice-validate.yml` | builds one sample per e-invoice format and runs the official validators on it at pinned versions — KoSIT (EN 16931, XRechnung, Peppol BIS), Mustang (Factur-X), the SdI and KSeF schemas (#2358); a server that does not answer leaves out its own samples only, and the summary names them |
| CI · SAF-T schemas | `saft-validate.yml` | builds one SAF-T Financial sample per profile and reads each against the schema its authority publishes, shipped under `test/fixtures/saft/` and pinned by SHA-256 — Norway 1.30, Luxembourg FAIA 2.01 (#2379) |
| Nightly · Browser walk | `browser-walk.yml` | walks the journeys of `tool/web/walk` through the built web app, each on a database of its own; a red one walks once more, and after each the rows that belong to a record of another business are counted; one line per journey in the run's summary |
| Nightly · Journey latency benchmark | `perf-bench.yml` | runs `tool/bench` on the large workload and gates its SHAPE — round trips, elements, frames, the retry budget. The wall clock is reported, never gated, and the record declares what is not measured at all |
| Release · Train (all platforms) | `release-train.yml` | one dispatch, every store, one commit: the ref is resolved **once** to a SHA and every leg builds that SHA or fails (#1446 C4) |
| Release · Android deploy (alpha, beta, production) | `play-deploy.yml` | Android only, one dispatch: pick the track (alpha, beta or production) and the branch, tag or SHA; the ref is resolved once to a SHA and `play-internal.yml` builds and uploads exactly that commit. No other platform, no nightly, no internal track |
| Release · Play track upload | `play-internal.yml` | builds the signed AAB from the pinned SHA and uploads it to the chosen Play track |
| Release · iOS TestFlight build | `ios-testflight.yml` | builds the pinned SHA, uploads, and optionally distributes to the external group |
| Release · macOS DMG | `macos-app.yml` | the desktop disk image, from the pinned SHA |
| Release · Windows MSI | `windows-msi.yml` | the desktop installer, from the pinned SHA |
| Release · Till firmware | `release-till-firmware.yml` | by hand only, no schedule and no push: its first step refuses to start without the release signing secret (`TILL_RELEASE_SIGNING_KEY`, key id in the variable `TILL_RELEASE_KEY_ID`, `deskilo-rel-…`); the ref is resolved once to a SHA, `till-firmware.yml` builds the images of exactly that commit, and each is packaged with `--production` and the release key, never a development key and no key generated. The packages, install images, licences and build instructions are kept as an artifact for 90 days; nothing is published (#5262) |
| Publish · Web app (GitHub Pages) | `web.yml` | the browser build on every PR the classifier calls browser-relevant, and on request the Pages deploy; records SHA and base href beside the artifact |
| Publish · Wiki pages | `wiki.yml` | after a merge to master that changes `docs/wiki`, copies its pages and pictures to the published wiki; a page that somebody changed on the wiki itself is left, named, and makes the run red |
| Publish · F-Droid release APKs | `fdroid-release.yml` | the libre APKs F-Droid reproduces against |
| Publish · Play Store listing | `play-listing.yml` | store texts and graphics |
| Status · Known weaknesses of parts | `known-weaknesses.yml` | once a day, asks osv.dev about the packages from pub.dev and npm in the lock files of what ships; new entries open one issue that names the run, and red means "not asked" (#5874) |
| Status · Play track availability | `play-availability.yml` | what Play actually serves, per track |
| Tools · Add iOS TestFlight tester | `ios-testers.yml` | invite one person |
| Tools · Dev APK (sideload) | `dev-apk.yml` | a one-off APK from any ref |
| Tools · Database preview | `db-preview.yml` | what `quality · database` will say about a migration, before its pull request opens: the replay from empty, the policies, the effective contract and the database tests in one job of about eight minutes; uploads the contract and the policy list ready to commit (#3751) |
| Tools · Branch check | `branch-check.yml` | the test folders or files a contributor names, on a pushed branch and a hosted runner, before the pull request opens: `scripts/branch_check.sh <branch> <test path>...` prints the total and the names of the tests that failed; each named path runs on a runner of its own (#4044); gates nothing (#4015) |

## Dependency maintenance and workflow audit

The Pub pilot updates the root `pubspec.lock`, weekly, with one version-update
PR open at a time and a seven-day release cooldown; a manifest changes only when
the new version needs it (`increase-if-necessary`: the ecosystem has no
lockfile-only value). It does not widen manifests, change `.flutter-version`, or
group the whole dependency graph into one PR.
Security updates have their own GitHub queue; no name exclusions are added.
Review each resulting lockfile with the pinned Flutter CI before extending the
pilot to independent packages. The existing Actions updater policy is unchanged.

Run the same audit locally on Linux x64 or Apple Silicon:

```bash
bash scripts/install_zizmor.sh /tmp/deskilo-workflow-scanner
bash scripts/workflow_audit.sh /tmp/deskilo-workflow-scanner/zizmor
```

The pinned, checksum-verified scanner writes `report/workflow-security/`:
revision, dirty-tree status, version, JSON locations and a Markdown summary.
First-party action tags accepted by the existing hygiene test appear as pinning
findings; they are policy differences, not newly introduced regressions.
The summary also compares the counts per rule, severity and confidence with
`.github/workflow-audit-baseline.json` (the counts at a recorded revision for
the pinned scanner): a count above its baseline is listed as a new finding, one
below it as resolved. A baseline written by another scanner version is shown and
not compared. The comparison is a review aid: it never fails a run. Record a new
baseline in a reviewed change with
`WORKFLOW_AUDIT_WRITE_BASELINE=1 bash scripts/workflow_audit.sh <zizmor>` and
commit the file (`test/tool/workflow_audit_summary_test.dart` pins its shape and
the scanner version).
The audit reports findings without suppressing tool/input failures. It does not
run fixes, request a token, upload SARIF, or change required status checks.
Remove the Pub entry to stop the pilot; remove `workflow-security.yml` to stop
the report and delete its two scripts and local binary directory to uninstall.

## Rules

- Sentence case after the group — `Android boot check`, not
  `Android Boot Check`.
- Verb-first when the workflow *performs* an action
  (`Add iOS TestFlight tester`); noun-first when it names what it produces
  or reports on (`Play track availability`, `macOS DMG`).
- `F-Droid` is always spelled that way — never `fdroid` in a display name.
- A parenthetical only for a real disambiguator: `(all platforms)`,
  `(sideload)`, `(GitHub Pages)`. Not for an explanation.
- Two workflows must never share a name: in a run list they would be
  indistinguishable.

Both rules that can be checked mechanically are enforced by
`test/lint/workflow_naming_test.dart`.

Every release leg runs `.github/actions/source-identity` right after its
checkout: red unless HEAD is the SHA it was given, and a
`source-identity-<leg>` artifact naming SHA, flavor, defines and base
href. Concurrency groups start with the workflow's own file name and
cancel only a superseded pull request; caches hold dependencies keyed on
a lockfile. `test/lint/workflow_source_identity_test.dart` reads the YAML
and holds that shape (#1446 C4, `docs/ci/CI_BASELINE.md`).

The database work runs as five parallel jobs, each with a stack of its own:
`quality · database` (the replay, pgTAP, policies, contract, payments, restore
drill, MCP), `quality · database races` (every script that needs two real
sessions), `quality · database lifecycle` (install/resume/upgrade), `quality ·
database archive` (the populated upgrade) and `quality · database topology` (the
physical topology).
Two classifier verdicts decide whether they run: `database` for the first four,
which read SQL, contracts and the scripts they start, and `topology` for the
last one, whose tests also run the app's own code. An app change that cannot
reach the SQL jobs therefore runs the topology alone, or nothing. `quality ·
report` needs all five and is red unless each succeeded.
Each job starts its local Supabase stack **once**, through
`.github/actions/local-stack` — the migration replay from empty (images from GHCR as the job, #3144), with the
database address as its output — and every discipline after it attaches
to that stack; nothing under `scripts/` starts one. Fixtures that stay in
the shared database (the restore seed) run after the steps that expect
only their own rows there; the drills that need a database of their own
run in the lifecycle and archive jobs. A producer added later (MCP, auth) that is an ordinary
database test is one more step after `migrations`, never a second stack.
`test/lint/local_stack_harness_test.dart` holds that shape (#1446 C5).

The one exception is the physical topology (#2561 C2). Three projects
cannot be schemas or endpoint labels on one stack, so the topology job starts
two more stacks through the same action with a `workdir`: P and W-B, each
with its own Postgres, Auth and Storage containers, project id, ports,
volumes and JWT secret (`scripts/topology_stacks.sh` prepares, seeds and
stops them), while the job's replayed stack is W-A. They exist only for
`test/topology`, which runs the production P profile and W reservation
code over real signed requests with database readback; ordinary
disciplines never attach to them. The row is `Physical topology`.

The fault cases (#2561 L2: SEP-R3, R4, R11) act on those stacks
physically: `scripts/topology_stacks.sh fault stall|block|restore
p|wa|wb|w|all` pauses (accepted, never answered) or stops (refused) a
stack's API gateway container after checking it is this job's (CLI
project label, published port, not auto-removed), and restore waits until
it answers again. `TOPOLOGY_DRY_RUN=1` prints the commands instead
(`test/tool/topology_faults_cli_test.dart`). Because they stop gateways
the other topology files use, `test/topology/topology_faults_test.dart`
runs in a `flutter test` call of its own after them, and `down` lifts any
fault left behind before the stacks stop. The new discussion's directory
at P (#2472 C2, `test/topology/personal_directory_test.dart`) blocks W-B
as well and lapses its membership facts at P (`topology_stacks.sh facts
fresh|lapse wa|wb|w`), so it shares that call with `--concurrency=1`.
Every case names the #2561 acceptance it proves (SEP-01 to SEP-06).

The generated code is gated in the required job and in the F-Droid audit
through one call, `scripts/generated_drift.sh` (#1446 C5a): build_runner
runs, and any `.g.dart` or `.freezed.dart` that differs from the commit
is named and fails the job.

The F-Droid audit keeps code generation and l10n under the FOSS lockfile,
then runs `server_choice_test.dart` and `backend_config_test.dart`, whose
libre behavior differs from the store build. Quality owns the full analysis
and test suite. The audit builds the release APK and checks its dex for
Google dependencies and its signing block for extra metadata. Both PR and
master-push filters follow the lockfile, push packages, flavour swap and
Android/build inputs; unrelated packages and guide edits do not start it.
The focused job has a 30-minute ceiling; its measured dispatch duration is
recorded on #3476.

## What this convention does *not* touch

Workflow names are **not** status-check contexts. Branch protection lists
job names — here `analyze · l10n gate · test · coverage`, `build`,
`deploy` — so renaming a *workflow* is free, while renaming a **job**
changes a required context and can block auto-merge until protection is
updated in lockstep. Do not rename a job to tidy a name.

`workflow_call` references resolve by path
(`./.github/workflows/play-internal.yml`), so the release train is
unaffected by a rename too.

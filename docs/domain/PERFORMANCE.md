<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Performance budgets: what is measured, what is not, and why

#1236. Before this, everything that measured anything in this repository
was one line of `android-boot.yml`, and its own comment says the number
was chosen to stop a flake. `grep -rniE "Stopwatch|elapsedMilliseconds|
benchmark"` over `test/`, `integration_test/` and `lib/` returned
nothing. "Feels fast on my phone" was the standard.

The table the issue proposed is a good list of *targets*. What follows is
each one against what this project can honestly measure, because a budget
nobody can measure is a number in a document, and this programme is about
replacing exactly that.

| target | status |
|---|---|
| floor-plan render at 60 fps | **not held.** An ALGORITHMIC draw-call budget is held — `test/perf/floor_plan_painter_test.dart`. A call count is not a frame rate |
| critical DB query < 200 ms | **held**, against a real planner at 5 000 rows — `supabase/tests/database/30_query_budgets.sql` |
| cold start < 2.5 s | **not held.** An EMULATOR ceiling of 12 000 ms is held — `android-boot.yml`. An emulator is not a device |
| screen transition < 300 ms | **not held in milliseconds.** Its SHAPE is — frames, elements and round trips, `tool/bench/` |
| booking interaction < 500 ms | **not held in milliseconds.** Its SHAPE is, and its retry component is — `tool/bench/`, `test/core/data/retry_test.dart` |
| API p95 < 500 ms | not held — needs production telemetry this project does not collect |

Four different kinds of evidence appear in that table and they are **not
interchangeable**: a draw-call count is algorithmic, a query budget is a
clock against a real planner, an emulator ceiling is a deadlock alarm,
and a journey's shape is a count of work. None of them is a millisecond
a member waited on a phone. #1456 added the fourth and rewrote the
wording of the first three, which had been drifting towards reading as
the third column of a device report.

## The floor plan: draw calls, not milliseconds

The canvas paints every office, desk, seat, image and avatar on every
frame, so its cost must be linear in what is on the plan. A
`seatsOf(desk.id)` inside the desk loop turns that quadratic, and the
fixture every other test uses — one office, one desk, one seat — cannot
tell the difference.

A scaling *ratio* was tried first, and measured. At 200 vs 800 desks the
real painter grew **3.1×**; the same painter with a deliberate
`plan.desks.where(...)` injected inside the seat loop grew **4.6×**. Both
sit under any threshold that would survive a shared runner, because the
quadratic term is a string compare and the constant term is Skia. **A
ratio test between those two numbers would look like a guard and catch
nothing**, so it is not in the suite.

What is in the suite counts the calls the painter makes to the canvas,
via a `CountingCanvas implements Canvas` — the same shape
`flutter_test`'s own `paints` matcher uses. That count is exactly the work
asked of the GPU, it is identical on every machine, and it is asserted per
element: four times the seats must issue about four times the calls, never
sixteen.

Proven to bite: injecting a per-seat loop over every seat takes
`drawRect` from 160 020 to 2 560 080, and the test names the call, both
numbers, and the usual cause.

A loose wall-clock ceiling sits beside it — 120 ms for a 100-desk floor,
about an order of magnitude above what it costs — to catch something
becoming slow *without* the call count changing: a shader compiled in the
loop, an image decoded per seat.

## The database: the index, then the clock

`30_query_budgets.sql` asserts, in this order:

1. **the indexes exist** — deterministic, and the thing that actually
   decides whether a query is fast. A table added without one fails here
   rather than on somebody's phone eighteen months later.
2. **the planner uses them at realistic scale** — 5 000 reservations in
   one workspace, `ANALYZE`d, then `EXPLAIN`. Postgres will seq scan a
   fixture-sized table and be right to, so a plan assertion means nothing
   until the planner has a choice.
3. **one clock**: `member_statement` over twelve months of ledger. It
   measures **73 ms** on the dev project; the budget is 400. Its job is to
   catch a 5× regression on a shared runner, not to measure the runner.

### A list of a real size (`scripts/take_on_volume_check.sh`)

A business that brings its files on the first day writes more in ten
minutes than in the following year. The check brings 2 000 customers,
5 000 items and 15 000 opening quantities through the calls the app makes
(200 lines each), takes all of it back and brings it again. It names the
longest call of every step and is red when one takes longer than 5 s: the
server stops a signed-in person's call after 8 s.

- **Measured on the shared runner: 2.4 s** for the longest call (checking
  items, the 24th of 26), 2.1 s for writing items, 1.2 s for writing
  opening quantities, 0.8 s for taking them back.
- It takes over nine minutes, so it runs at night, or when somebody names
  it (`db-preview.yml`, input `race`), not on every merge.
- It runs `ANALYZE` between checking and writing. The server's upkeep does
  the same at a moment nobody chooses, and it matters: with the numbers of
  an empty table in its books, the planner asked "does this line's record
  stand?" for every row of the table instead of for the two hundred in
  hand, and one call took 8.9 s. A check that leaves the moment to chance
  is green on most days and says nothing about the others.

## Cold start: reported, not held at 2.5 s

`android-boot.yml` measures `am start -W` `TotalTime` and fails over
12 000 ms. The baseline reading is 7 528 ms, and run #99 flaked at 8 002
against a then-8 000 budget — two milliseconds of scheduler jitter.

**That 7.5 s is an emulator on a shared runner, not a phone.** Tightening
it to the issue's 2.5 s would fail every run; keeping 2.5 s as a written
target while gating at 12 000 would be a fiction. So the number is
reported each run and the gate stays where it is, catching the
order-of-magnitude regression it was built for — a startup deadlock —
which is what it honestly can catch.

Holding 2.5 s needs a real device. That is a physical-lab question, not a
CI one, and pretending otherwise is how the 12 000 got written in the
first place.

## The journeys: their shape is held, their milliseconds are not (#1456)

Screen transition and booking interaction are user-perceived times, and
both are dominated by two things no harness here has: a compositor with
a real frame schedule, and a network. So the benchmark measures what is
exact — the **shape** of each journey — and reports the clock beside it
without gating on it.

### The recipe

```
flutter test tool/bench                    # take the measurements
bash scripts/perf_gate.sh report/perf.psv  # turn them into a verdict
```

Nightly and on demand as `Nightly · Journey latency benchmark`, never on
the pull-request path: a PR run is already 1 466 s p50
(`docs/ci/CI_BASELINE.md`) and these numbers are a trend, not a merge
decision. The record, `report/perf.psv`, carries its own conditions —
source SHA, build mode, host, dataset, backend, sample count — because a
latency number whose hardware and dataset are unknown cannot be compared
with anything.

### The workload

`tool/bench/workload.dart`, deterministic, three sizes. The journeys run
at the largest: **20 rooms, 200 desks, 800 seats, 2 000 reservations**.
The suite's own fixture is one office, one desk, one seat, where an N+1
read is invisible. The ledger is deliberately not re-seeded here —
twelve months of it against a real planner is `30_query_budgets.sql`.

### The three costs, kept apart

A single "booking took 480 ms" hides which half regressed, so nothing is
added up:

| cost | how it is measured | gated |
|---|---|---|
| network | backend **round trips**, counted at the repository seam | yes |
| UI | **elements** built and **frames** pumped | yes |
| UI | wall clock, p50 and slowest of nine samples | **no** — it measures the host |
| retries | `kRetryDelays` — attempts and the worst-case wait | yes |

Round trips rather than server milliseconds: this backend is in memory,
and a per-trip latency constant would be an assumption dressed as a
measurement. The count is exact on every machine, and it is the thing
that turns a 200 ms network into a two-second wait.

### The readings, 2026-09-20, large scale

| journey | trips | elements | frames | wall p50 / slowest |
|---|---|---|---|---|
| boot → usable Reserve hub | 7 | 1 737 | 17 | 376 / 1 883 ms |
| plan → month transition | 1 | 2 844 | 6 | 134 / 293 ms |
| tap → committed booking | 4 (sheet: **0**) | 1 842 | 4 + 5 | 107 / 246 ms |

Read the clock column as this laptop, headless, no compositor, nine
samples. The slowest sample of each is the first one, which also pays
the VM's warm-up; that spread is the reason the clock is reported rather
than gated.

The booking row splits where the issue asks it to: the sheet is the
member's **immediate feedback** and costs **zero** round trips, and the
four trips are what it takes to reach an **authoritative** answer — the
write itself plus the reads the hub refreshes with. The benchmark
asserts the booking row exists afterwards, because a journey whose tap
hits nothing measures nothing (#1339/#1446).

The retry component is not simulated: it is read out of `kRetryDelays`,
so the worst case a member waits before being told they are offline —
3 attempts, 700 ms of backoff — moves when that policy moves and never
otherwise.

### Why a missing measurement is a failure

`scripts/coverage_gate.sh` used to warn and return for a layer with no
measured lines, so two of three floors passed by never being measured
(#1446 R2). `perf_gate.sh` therefore fails on an absent row exactly as
loudly as on a number over budget — and on a missing condition, and on a
record that has stopped declaring what it does not measure.
`test/lint/perf_gate_test.dart` drives the real script over every one of
those, including an injected regression: an N+1 over 800 seats takes the
first journey from 7 trips to 807, which the benchmark itself proves in
`the trip count catches an N+1 the frame count cannot`.

## The onboarding recipes: correctness first, then friction (#1456)

The 22 September extension of #1456 asks for onboarding to be measured
on the same seam, not a second framework. Seven named recipes run in
`flutter test tool/bench` beside the journeys and land in the same
`report/perf.psv`, each the real app through the real router with the
suite's fakes behind the repositories:

| recipe | from → to |
|---|---|
| `returning_entry` | a person with two spaces opens the app on B → B's Reserve hub, as B's member |
| `first_signup` | sign-up → the server's e-mail → consent once → onboarding |
| `invitation_join` | an invitation link from outside → read-only review → ONE Join → the waiting room → approved → the space |
| `owner_first_booking` | the suggested set-up → Create → the start page → Reserve and its Get started card → a first booking the repository holds |
| `byo_signin` | an organisation's server code → verified by a probe → saved → restart → a native sign-in there |
| `pending_leave_return` | a pending member leaves the waiting room for Profiles, and asks for then gives up assistant eligibility by link → back in the waiting room each time |
| `wizard_keyboard_back_edit` | the creation wizard with the soft keyboard up, Escape to close the open list and again to go back, an edit, forward → both answers in the space created |

**A run is a success only after the recipe asserted its authorized
screen or domain result** — the booking row, the saved server, the
waiting room, B's name and B's role. One that skipped the assertion is
`incomplete`; one that showed another space's answer, lost a field or
sent the person back to a screen they had left is `incorrect`, however
few frames it took; one the provider refused is `refused`. The gate
fails on anything but `success 1`.

What each run records, raw and never summed into a score
(`tool/bench/recipe_probe.dart`):

- **tap → acknowledgement, apart from completion.** Frames to the first
  visible acknowledgement, to the first frame the semantics tree carries
  it (the action reads as disabled, or a banner has words), and to the
  authoritative answer. Held for 30 frames, a provider moves only the
  last of the three.
- **entry → first usable authorized screen**, with every route rendered
  on the way that is not one of the recipe's stops (a flash) and every
  separate loading episode (a second one is a duplicate loading screen).
- **friction**: decisions, fields typed, fields the app made the person
  type again, Back corrections, the person's own edits, required
  confirmations beside duplicate unchanged ones, retries, and provider
  round trips by call.
- **waits** for a human, an e-mail or a provider, as counted episodes.
  How long they last is not measured and is never folded into app time.

The frames are 16 ms pumps of fake time on a headless VM: a count of
work between two boundaries, not a frame rate. The gate holds each
recipe's round trips at the reading (one extra request is red), no
flash, no re-entry, no duplicate confirmation, at most one loading
episode, acknowledgement within 5 frames and completion within 10 with
providers that answer at once — more would be a dwell the app added.

`test/perf/onboarding_recipes_test.dart` runs on every pull request and
proves the measurement cannot be fooled: a held provider separates the
acknowledgement from completion; a refused one is refused, not fast;
lost input, a session that bounces the person to sign-in and back, and a
membership cache that shows A's owner role in B are each incorrect —
the last with one round trip FEWER than the honest run; reduced motion
ends in the same state as normal motion (and in fewer frames, so it was
in force); a dismissed Get started card is not a booking; one extra
membership read and one extra rebuild of the app each show up as
exactly that against the same recipe's baseline.

Two measured limits, stated so nobody relies on more. The first mount in
a fresh test binding rebuilds the root focus scope once more than any
later one, so the benchmark counts from its second sample and requires
the rest to agree exactly. And a lone extra `setState` on one widget is
NOT reliably visible in the rebuild total: the frame it schedules can
coalesce another element's two rebuilds into one (15 798 both ways when
tried). The count holds rebuilt work — a subtree building again — not a
single rebuild.

## Fifty businesses on one server

A server holds many businesses in one set of tables. Whether that stays fast, and whether tables of their own would be faster, was measured on 28 Dec 2026 on the local database (Postgres 17 in one process, no network), with 10,000 ledger entries per business.

| | 1 business | 50 businesses |
|---|---|---|
| Shared tables, last 50 entries | 1.9 ms | 3.2 ms |
| Shared tables, balance of every member | 2.4 ms | 3.4 ms |
| Shared tables, one member | 0.24 ms | 0.22 ms |
| A part of the table per business, the same three | | 1.9, 2.3 and 0.23 ms |
| A schema per business, all tables empty: size | 98 MB | 1,285 MB |
| A schema per business: objects in the database | 5,753 | 122,912 |

What was decided:

- One set of tables for all businesses, held apart by row security, stays. A schema per business is 13 times the size before the first record is written, 3,448 functions would have to find their tables anew, and no read that matters gets faster.
- No table is split by business now. It gains about one millisecond, and 567 unique keys on 373 tables would change. It is measured again with the memory of a real server and several people at once (#5180, row 8).
- A server takes a set number of businesses: 50 at first, from 1 to 500, with a business and its test copy counted as one. Its operator reads how full it is on the Diagnostics page (businesses, size of the database, people, largest tables), changes the number there and closes the server to new ones. A server never closes itself because of load: the operator sees the figures and decides.
- At 80 percent of the number and when it is full, the operator is told once for that number.
- A demanding customer gets a server of their own with the installer. Moving a business there is #5721.

What holds it: `supabase/tests/database/1488_room_for_businesses.sql` (the number, the pair, the notices, the rights) and `scripts/room_for_businesses_race.sh` (two creations at once and one place left).

## What the jobs of a server did, and who reads it

A job the database runs by itself keeps one row in `maintenance_runs`: when it began and ended, how many records it did, and which it could not do, each with its kind, its id, a word for the reason and since when. A name or an amount never stands there. The same failures renew the latest row instead of adding one, so a job that runs every minute does not fill the table.

The operator reads it together with the history of `pg_cron`, on the Diagnostics page (Jobs) and in the check of the installation. Both ask one function, `jobs_state`: it takes the list of jobs from `scheduled_jobs()`, looks at the newest 60,000 runs of the history (more than two days, by its key) and calls a job late when no run began for twice the time between two runs. Nobody else reads it: `instance_jobs_v1()` refuses everybody but the operator.

What holds it: `supabase/tests/database/1502_the_operator_sees_the_jobs.sql` (each state, the rights, the reading by the key) and `test/core/instance/installation_job_words_test.dart` (the list is what the migrations schedule, and each job has its words).

## What is still NOT held, and needs a device

Plainly, so that nothing above is read as more than it is:

- **cold start on real hardware.** Unmeasured. `android-boot.yml`'s
  12 000 ms is an emulator ceiling for a startup deadlock; the 7 528 ms
  baseline is a shared runner. Neither is a device number, and 2.5 s
  remains a target nobody has measured against.
- **frame timing and jank.** Unmeasured. There is no compositor in
  `flutter test`; the draw-call budget is an algorithmic control and the
  frame counts above are pump counts, not 16.7 ms deadlines.
- **transition and booking milliseconds as a member feels them.**
  Unmeasured. Frames and trips are counted; milliseconds are not.
- **server time.** Unmeasured. The benchmark's backend is in memory.
- **API p95.** Unmeasured, by a privacy decision — see below.
- **the onboarding recipes on a device.** Step, keyboard and reflow
  frame timing need a profile build on hardware; the semantic
  acknowledgement is read from the semantics tree, not heard through
  TalkBack or VoiceOver; how long a person takes to open an e-mail or an
  administrator to decide is counted, not timed; and no participant has
  run a recipe, so nothing here claims comprehension or felt friction.

Each of those is declared in `report/perf.psv` itself, as an
`unheld|` row with its reason, and the gate fails if one disappears:
dropping the honest "not measured" is exactly how a 2.5 s target nobody
holds gets written down as if it were held. Closing them needs named
physical hardware, a staged backend and consenting participants, which
is a lab question, not a CI one.

## API p95

Needs request timing collected in production. This project collects none:
there is no analytics, by design (`PRIVACY.md`), and the trace log is
local to the device and redacted (#1240). Measuring a p95 would mean
adding telemetry, which is a privacy decision and not a performance one.
It is listed here so the absence is a decision rather than an oversight.

## Audit of 2026-10-30 (#2961)

`PERFORMANCE_AUDIT_2026-10-30.md` holds the measured server state (dev statistics and an EXPLAIN of the events page), the client paths that repeat work, and the CI timings. The budgets in the table above are unchanged. What was not measured is listed there with a device recipe. The fixes are #3098–#3103, each with a counter test.


### The events page and `event_types_in_view()` (#3099, 0613)

The 100-row events page, as the owner of the busiest dev workspace, `EXPLAIN (ANALYZE, BUFFERS)` through RLS, measured on 2026-10-30:

| | page (Limit) | `event_types_in_view` (SubPlan 1) | shared hits |
|---|---|---|---|
| before (0400 helper) | 46.6 ms | 44.6 ms | 1,794 |
| after (0613 helper) | 21.1 ms | 19.8 ms | 1,440 |

The plan is unchanged (`events_workspace_created_idx`, hashed SubPlan 1). Only the helper got cheaper: it used to call `event_type_view_permissions(type)` once per held permission and event type. Now each type maps to its permissions once. For the person in 22 workspaces, the helper returns the same 594 rows (0 differing) in 70 ms instead of 131. `30_query_budgets.sql` holds the page under 100 ms at 5,000 events (dev: 8 ms after, 30 ms before).

### The instance bundle shipped gzipped (#3102)

`assets/instance/bundle.json` holds every migration's SQL and the edge functions' sources for the instance wizard. A build-time asset transformer (`packages/deskilo_asset_gzip`, deterministic: no time stamp, no platform byte) gzips it. When this was measured the repository kept the plain file; since December 2026 the transformer makes the file itself, see below.

| measured 2026-10-31, at 0616 | before | after |
|---|---|---|
| `flutter_assets/assets/instance/bundle.json` | 17,375,176 B | 3,019,896 B |
| release APK, arm64 (`--split-per-abi`) | 90,007,388 B | 89,980,604 B |

The APK barely moves because an APK already deflates its JSON assets. The 14 MB is won where assets sit uncompressed: the iOS app bundle once installed, the web build, its service-worker cache, and any web host without transport compression. The loader reads either form and decodes off the UI isolate.

Since December 2026 the transformer makes the file from `supabase/` instead of reading a committed copy. The packed file is byte for byte the same. Measured on 29 December 2026 at migration 1499, on a Mac:

| | committed file | made by the build |
|---|---|---|
| the transformer alone | 1.0 s, 304 MB | 2.2 s, 370 MB |
| files of a checkout | 451 MB | 398 MB |
| the packed file in the app | 9,559,806 B | 9,559,806 B |

The bytes are gathered in large pieces: the first version gathered small ones and took 1.5 GB beside the compiler.

The transformer must be a regular `dependency`, not a `dev_dependency`. As a dev dependency, a release Android build re-registered the dev-only `integration_test` plugin and failed to compile (`GeneratedPluginRegistrant`). The package is pure Dart and the app imports none of it.

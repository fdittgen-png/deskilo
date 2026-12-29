# ADR 0053 — Compatibility of the app, the installation and the features: three numbers, one verdict per installation, the rules of change

**Status:** accepted · **Date:** 2026-11-22 · **Refs:** #3728, #3727, #3726, #3729, #3730, #3731, #3732, #4155, ADR 0051

## Context
One app talks to several installations at once (the personal home, a
business hosted elsewhere), each at its own schema version. Migrations are
applied to the reference installation before a branch is first pushed (the
`deskilo-supabase-migration` skill) and by the operator elsewhere, so "the
app is ahead of its installation" is the normal state between a merge and
the operator's run. The release train (`.github/workflows/release-train.yml`)
has no installation in it: `resolve`, the platform legs, then `report`.

This record fixes the words, the rules and the inventory. It changes no
behaviour. Where a thing below does not exist yet it says **does not exist
yet** and names the leaf that builds it. Counts are deliberately absent
(AGENT_RULES, "Never write a count of this repository down"); the commands
named below print them.

## Decision

### 1. Three numbers, compared per installation

| Number | Who states it | Unit | Exists today? | Where |
|---|---|---|---|---|
| **built against** | the app | schema number | yes | `requiredSchemaVersion`, `lib/core/instance/schema_compatibility.dart`; pinned to the last migration by `test/lint/migration_version_marker_test.dart` |
| **needs at least** | the app, and each feature | schema number | **no.** The app has only the built-against number (it is used as "needs"). A per-feature "since" exists for four features, `featureOperationSince` in `lib/features/workspace/domain/feature_operation.dart`, but it is compared with the build's number, not the installation's | K2 (#3729) |
| **accepts at least** | the installation | the app's **compatibility number** | **partly.** The app carries the number (`appCompatibilityNumber`, `lib/core/instance/app_compatibility.dart`) and reads the floor (`appFloorProvider`, `lib/core/backend/app_floor.dart`); the server's `deskilo_app_floor()` arrives in a later migration, and until then an installation without it answers "no floor" | K1 (#3726) |

Three terms are fixed here because three readers have confused them:

- **Schema number** — the value of `public.deskilo_schema_version()`, written
  by the last statement of every migration (AGENT_RULES, "Every migration ends
  with its version"). Read once per process by `readSchemaVersion` in
  `lib/core/backend/schema_version.dart`. A missing function is an *answer*
  (the server predates 0226, so it is `behind`); a timeout or no network is
  *not* an answer (`SchemaVersionUnavailable`, so `unknown`, which never
  blocks). The doctor reads it the same way (`lib/core/instance/instance_doctor.dart`).
- **Compatibility number** — one integer the app carries, **independent of
  the schema number**, raised by a release that an installation may need to
  require, and published the same way on every distribution channel. It does
  not exist yet (K1). The application version in `pubspec.yaml` is not it: it
  names a build, not a requirement. A schema number cannot tell two app
  releases apart (two releases can share a schema and differ in a client fix
  the installation must demand), so "accepts at least" is stated in this
  number and never in a schema number. An app from before the number exists
  counts as the lowest. A version an app states about itself is not a
  credential: an old contract can only be ended by the server.
- **Release** — a git tag `v<version>+<build>` that the release train builds
  (`git tag --sort=-creatordate` lists them). **Available on a channel** means
  published to that channel's users, not tagged. K4 and K5 count in releases
  *available on a channel*. The milestone called v2.2 is neither a
  compatibility number nor a database marker.

The counterexample the decision is tested against: app A and app B are both
built against schema 717; B contains a client fix an installation must
require. A floor stated in the compatibility number rejects A and accepts B
without pretending the database changed. A newer app built against a
different schema, on an older but sufficient server, is judged by the
schema numbers alone. The two comparisons stay separate.

Today, only the first number exists, and the gate it feeds is
`lib/app/schema_gate.dart`: `behind` sends every route except the server
screens, the help, the privacy page and the Demo to `/server-update`;
`ahead` and `unknown` gate nothing.

### 2. What a person sees, per installation

| Situation | Behaviour | Exists today |
|---|---|---|
| installation older than the app needs | one screen for that installation: it needs an update; an administrator sees which migrations | partly: `behind` blocks the whole app, not only that installation; the migrations list is the doctor's |
| installation older than a feature needs | the app works; that feature is not offered; an administrator sees why | no (K2) |
| installation newer than the app | the app works and ignores what it does not know; a soft notice | works (`ahead` gates nothing); the notice does not exist |
| app older than the installation accepts | blocked for that installation, with the way to update | partly (K1): the installation the app is signed in to, with the update screen and the way out; connected installations follow with K2's per-installation reads |

Other installations are never affected by one installation's verdict. Today
the verdict is one per process, for the app's own client; making it per
installation is part of K1 and K2.

### 3. The rules that keep an older app right
These bind every migration and every contract change from the day this
record is accepted, including v2 and v2.2 leaves under review.

1. **Add, move the readers, remove — three steps.** A removal or a
   narrowing comes only after the installation's "accepts at least" was
   raised past the last app that read the old shape. Until K1 exists nothing
   can raise that floor, so until then nothing is removed or narrowed.
2. **A function keeps its meaning for a caller that does not send a new
   parameter.** A new parameter has a default that reproduces the old
   behaviour. A changed signature is a new function, not a changed one.
3. **No second meaning.** A column or a status value is never given a
   second meaning; a new meaning is a new column or a new value.
4. **An object the app writes whole is merged on the server, never
   replaced.** An older app writing back an object must not delete keys it
   does not know.
5. **Tolerant reading.** Everything read from a server tolerates what it
   does not know: an unknown feature, business kind, status, part of a
   proposal. Tolerant means one of three words, stated per reader:
   - **refuse** — the whole thing is rejected with a named reason;
   - **ignore** — the unknown part is dropped, the known part is used;
   - **show generically** — the unknown value is displayed as what it is
     (an unlabelled state, the frozen text), never as a guess.
   A fourth behaviour is **not allowed**: *default silently* — reading an
   unknown or missing value as a known one (an unknown status read as
   `draft`, an unknown version read as 1). A reader that must fall back
   falls back to a state that asserts nothing (`unreviewed`, `unknown`).
   The enforcement is K3 (#3730); this record names the rule.
6. **A migration states its effect on apps**, on its own line beside the
   risk line (section 4).
7. **Everything stored or exchanged with a version of its own names it**,
   and its reader says what it does with a higher one (section 5).
8. **Optional fields a reader drops are not a filter.** A search filter, a
   limit or a permission is not optional for an older app: a server that
   cannot be filtered by an older app says so rather than ignoring the
   parameter (decided on #3553).

### 4. The line every migration carries
Next to `-- risk:` (second line, AGENT_RULES) the file carries one line:

```
-- apps: additive
-- apps: needs app at least N
-- apps: breaks apps below N
```

`N` is a compatibility number. `breaks apps below N` raises "accepts at
least" in the same file. `additive` is the default claim and is the one a
reviewer checks against rules 2 to 4. The line is **required from the next
migration after this record**; earlier migrations are classified by the
consumer-contract comparison, not by a header. It is **enforced from
migration 0898** by `test/lint/consumer_contract_test.dart` (K4, #3731).
The comparison that proves a released app's calls still exist is the
**consumer contract**: what the app calls (functions with the parameters
it sends, tables with the columns it reads and writes), extracted from the
release tag's source by `tool/consumer_contract.dart` into
`contracts/consumer/releases/<tag>.json`, and checked against the schema
after all migrations by `scripts/consumer_contract_check.sh` in the
database job. A call that reads a missing function as an answer
(`isMissingFunction`) is listed as optional.

The contract also names what the app reads out of each answer: per function
its readers and the paths they read (`available`, `sends[].id`), followed
from the call to the reader in the source of the tag. The check looks for the
last name of each path in the text of the function and of the public functions
it calls, comments left out, in what they declare to give and in the columns
of the rows they turn into objects. A name found nowhere fails with the
release, the function, the path and the reader. A difference that is meant has
its line with a reason in `contracts/consumer/answers_meant.json`.

What that proves is limited, and the check says how far it went for each
release:

- a name that is still somewhere in the text counts as given. A name that moved
  into another object, a value of another kind and a value that became empty
  are found only for the functions of the notes below; for every other function
  they stay the review's to catch (rules 2 and 3);
- the names the server of the release itself did not give are not judged. A
  reader that serves several answers asks each of them for everything; these
  names stand under `not_given` in the contract;
- an answer whose reader the syntax does not show is not judged. For this tree
  these functions stand in `contracts/consumer/answers_not_followed.json`,
  which only gets shorter; a release carries its own list;
- a contract written before the answers were read is named as "answers not
  known".

A contract is written in three steps: `tool/consumer_contract.dart --root TREE
--source TAG --write FILE` on the tree of the tag, `consumer_contract_check.sh
DB --not-given FILE` on a database with the migrations of that tag, and the
first command again with `--not-given` and those lines.

**The answers that must not go wrong** are held by what they really contain.
For sign-in and businesses, bookings, invoices and payments, the till and the
doors, the functions whose answer decides whether a person gets in, books,
issues or is paid for an invoice, sells or opens a door have notes in
`contracts/consumer/answers/<area>.json`: per function the cases it was asked
in, and per path the kind of the value (text, number, flag, list, object), the
cases in which it may be empty and those in which it may be missing. `chosen`
in each file says which functions of the area and why. The notes hold no
contents, only names and kinds.

- *The database gives them.* `supabase/tests/database/*_answers_*.sql`, one file
  per area, seeds a small business, asks each function in each case as the
  person the app asks for, and compares every element of every list. A noted
  name that is gone or moved, another kind and an empty value the notes do not
  allow are red with the function, the case and the path. A name that was only
  added passes.
- *A release still gets them.* The contract of a release carries as
  `answer_kinds` what the server of its tag answered to the same questions.
  `test/lint/consumer_answer_kinds_test.dart` holds today's notes to them for
  what the app of the release reads; a name gone, of another kind, now empty or
  now missing is red with the release, the function, the path and the reader.
- *The app reads them.* `test/core/data/consumer_answer_readers_test.dart` gives
  a sample of each noted case to the reader the app uses: it may neither fail
  nor ask for a name the notes do not have.

After a meant change of such an answer, `dart run tool/consumer_answers.dart`
takes the notes from the test's own output (its header says how), and a
difference from a release has its line in `answers_meant.json` with
`difference`: `gone`, `kind`, `empty` or `missing`. A contract written by
`tool/consumer_contract.dart` takes the notes of its tree along.

Not proved by it: what a value means, such as an amount in another unit or a
new word for a state; the functions outside the notes, of which only the names
are checked; tables the app reads directly, and edge functions. Where no case
fills a value or gives a list two elements, the notes say `not known`, and
`not_seen` lists what the app reads and no case showed. A reader that takes a
wrong value for an absent one does not fail on it, so the comparison of the
answers has to find it, not the sample.

### 5. Everything that has a version of its own
Measured in the code on master `55fc2cd68`; each row's *field* is the wire
or file key that carries the version, and *reader* is what the code does
with a different one. To re-measure: search the hand-written Dart under
`lib/` and `packages/` for wire keys that contain `version`. Refuse,
ignore and show generically are as defined in section 3, rule 5.

| What | Field | File (reader) | A higher version | A missing or unreadable one |
|---|---|---|---|---|
| the schema the app is built against | `requiredSchemaVersion` | `lib/core/instance/schema_compatibility.dart` | server newer: `ahead`, ignores what it does not know | server without the function: `behind`; no answer: `unknown`, never blocks |
| the server's catalogue (routines, constraints, triggers) | none; one digest per line | `assets/instance/contract.txt`, generated by the database job | not read by any app; compared by CI only | n/a |
| the instance bundle | none; the number of its newest migration | `assets/instance/bundle.json` in the app, made from `supabase/` by each build (`packages/deskilo_asset_gzip`); the repository holds a small fixed file there | **refuse**: only the number equal to `requiredSchemaVersion` sets up or checks a server | **refuse**: the build ends, and the app says that its installation is incomplete |
| a feature | the `WorkspaceFeature` enum, the manifest and the server's `feature_registry()` | `lib/features/workspace/domain/feature_manifest_*.dart`, generated into SQL by `feature_registry_sql.dart` | not read by a version; a stored flag over the registry default decides (`feature_registry_sql.dart`) | a missing stored flag takes the registry default |
| a feature's assessment | `schemaVersion` of the stored assessment | `lib/features/workspace/domain/feature_lifecycle.dart` | **show generically**: another version reads as `unreviewed` | `unreviewed`; an unknown lifecycle reads as `active` |
| a feature's operation classes | `featureOperationSince` (a schema number) | `lib/features/workspace/domain/feature_operation.dart` | n/a | a feature without an entry claims nothing |
| the public network protocol and each operation | `protocol_versions`, per operation `versions`, request header `x-deskilo-operation: <id>@<version>` | `contracts/public_network/operations.json`, `lib/core/public_network/public_network_negotiator.dart`, `public_network_codec.dart` | **refuse**: no common version is `versionUnsupported`; the server refuses a version it does not support; a required term the codec does not know is `unknown required term`. The unknown-value semantics are stated in the contract file and are not restated here | an unlabelled request means the operation's `unlabelled` version; a server without roles is read as combined |
| the assistant's operations | `version` of `deskilo.mcp.operations` | `contracts/mcp/operations.json`, generated into `lib/core/mcp/mcp_contract.g.dart` (`mcpContractVersion`) | compiled in: no reader of a higher version exists | n/a |
| a person's bookings page from another installation | `schema_version` | `lib/features/reservations/domain/my_reservations.dart` | **refuse** on any difference, lower or higher (`incompatible`); an unreadable single item is counted in `unreadable`, never guessed | refused (the integer is required) |
| a booking intent kept on the device | `schema_version`, stamped with the built-against number | `lib/features/reservations/domain/booking_intent.dart` | not compared: it is stored, not checked | **default silently** to 0 for a missing or non-integer value; an entry missing a required field is dropped. The stored number is not used to decide anything. |
| the direct-message and inbox pages | `schema_version` | `lib/features/directory/domain/personal_message_directory.dart`, `inbox_sources.dart` | **refuse** on anything but 1 | refused |
| the accounting source snapshot | `version` | `lib/features/money/domain/accounting_source_snapshot.dart` | **refuse** on anything but 1 | refused |
| a line's frozen facts | `version` | `lib/features/money/domain/invoice_line_text.dart`, `presentation/settlement_texts.dart` | **show generically**: the caller prints the frozen label | the same |
| a commercial line snapshot | `version` | `packages/deskilo_invoice_model/lib/src/commercial_line_snapshot.dart` | **refuse**: `CommercialLineUnsupported(unknownVersion)`; an unknown supply is refused too | refused as malformed |
| a business kind's profile | `profile_version`, `profile_digest` | `lib/features/workspace/domain/business_kind.dart` | not compared | **default silently** to 1 with an empty digest (a server from before 0834). The digest is empty, so a review against it cannot be taken for another; K3's list |
| a workspace template | `schema_version`, `template_version`, the server's `supported_schema_versions` and `status` | `lib/features/workspace/domain/workspace_template.dart`, `template_inspection.dart` | the server decides: `unsupported_version` is read as a status; any status the app does not know reads as `unknown` | **default silently** to 1 for both versions. Not allowed by rule 5; K3's list. |
| a workspace export | `format_version` and `schema_version` | written by `lib/features/workspace/domain/workspace_export_bundle.dart` | **there is no reader in the app** | n/a |
| a person's export | `format` and `version` | `lib/features/me/domain/personal_export.dart` | **refuse** (`malformed`) | refused |
| a report layout file (XML) | root `schema`, `version` | `lib/features/money/domain/report_layout_file.dart` | **refuse** (`unsupportedVersion`) | refused |
| a report design file (JSON) | `version` | `lib/features/money/domain/report_design_file.dart` | **refuse** (`unsupportedVersion`) | refused |
| a workspace file (XML) | `version` on `deskilo-workspace` | `lib/features/workspace/domain/workspace_xml_part2.dart` | **refuse** (`unsupportedVersion`) unless in `WorkspaceXmlSchema.supportedVersions` | refused (the attribute is required) |
| a BI visual | `metricVersion` (1..99) | `lib/features/workspace/domain/bi_report_visual.dart` | outside the range: the visual is dropped (**ignore**) | the visual is dropped |
| the accountant CSV | `format_version` | written by `lib/features/money/domain/accountant_handoff.dart` | no reader in the app | n/a |
| a recorded task guide and package | `schema_version`, `action_contract_version`, `package_version` | `packages/deskilo_task_recording/lib/guide_codec.dart`, `package/task_package.dart`, `package/storyboard_review.dart` | **refuse** above the app's own number; an older one is read | refused |
| the support bundle and its evidence | `version`; `schema_version` of the evidence | `lib/core/diagnostics/support_bundle.dart` (written), `support_evidence.dart` (read) | the evidence reader returns nothing on anything but 1 (**ignore**: the evidence is unavailable) | the same |
| a setup journey, a quote draft, a local setup step | `version` | `setup_journey.dart`, `customer_quote.dart`, `setup_step_draft.dart` | **not a format version**: an edit counter used as an optimistic lock (`p_expected_version`). Never read as a catalogue version | n/a |
| a till board's update (firmware manifest) | `version` (major.minor.patch), `min_version`, `policy_seq`, `key_id`, `expires`; no format number of its own | `firmware/till/components/ota/update_manifest.h` (read on the board), written and signed by `firmware/till/tools/package_release.py` | **refuse** anything but a newer version: the running version or older is `not_newer`, below `min_version` is `below_minimum`, a lower `policy_seq` than the board took is `replay`, a key outside the build's trust list is `unknown_key`, a passed `expires` is `expired`. A package with `--production` is refused unless its key id reads `deskilo-rel-…` and its image trusts no development key | **refuse** (`unreadable`): nothing is written |
| the server protocol a till firmware speaks | `protocol_min`, `protocol_max` in the manifest (packaged as 1..1); the board speaks major 1 (`TILL_PROTOCOL`); the till profile's `protocol.major` | `firmware/till/main/ota_update.c`, `update_manifest.h`; `firmware/till/main/profile.h` with `contracts/embedded_till/v1` | **refuse**: an update that does not speak the board's major is `protocol`; a profile of another major is not sold from (`protocol_major`) | the manifest is `unreadable`; a profile without one is `protocol_missing` |
| a till board's journal (its kept records) | `journal_schema`, `journal_read_min` in the manifest (packaged as 0, 0); the board writes schema 0 (`TILL_JOURNAL_SCHEMA`) | `firmware/till/main/ota_update.c`, `components/ota/update_manifest.h` | **refuse** an update that cannot read the records on the board (`journal`); one that writes another schema is taken, and its restart waits until the records waiting for the server are taken (`update_controller.h`) | the manifest is `unreadable` |
| a till board's install package | `format` (1) | written by `firmware/till/tools/package_install.py`, read by `lib/core/devices/data/firmware_package_json.dart` | **refuse**: a format other than 1, an unknown chip or an image off a sector is unreadable, never half read | refused |
| the USB link's frames | the first byte of every frame (1: `ULF_VERSION`, `usbLinkVersion`) | `firmware/till/main/usb_link_frame.h`, `lib/core/devices/usb_link_frame.dart`; the vectors both pass: `test/fixtures/usb_link_frames.json` | **refuse** the frame (`version`; an unknown kind is `kind`); a port that answers with another version, or with no frames at all, is said as a board whose firmware is older than the link (`usb_link_relay.dart`) | a frame whose length or CRC does not hold is refused and the reader finds the next one |
| a till board's hello on its USB link | none: JSON `{id, fw, link, ready: {role, rev}}` | `firmware/till/main/usb_link_hello.h`, `lib/core/devices/data/usb_link_hello.dart`; `test/fixtures/usb_link_hello.json` | **ignore**: a `link` value the app does not know reads as no state; unauthenticated, shown to a person, never trusted for a decision | no `id`: no hello. No `ready` (a firmware older than the ready hello): an install on the USB link is not finished, and its wait ends at its limit under **Waits** |
| a till board's proof on its USB link | the label `deskilo-usb-proof-v1` inside the HMAC; JSON `{c, id, host, mac}`; a challenge of 16 to 64 bytes | `firmware/till/main/usb_link_proof.h`, `lib/core/devices/board_proof.dart`, `data/usb_link_proof.dart`; `test/fixtures/usb_link_proof.json` | **refuse**: another label gives another MAC, and the app gives no code | a missing field is no answer: the wait goes on until its limit |
| the app and schema a till firmware needs | none: the firmware states no minimum app or schema number. The server registers each board profile and use in a migration (`0981` boards, `1016` E32R28T, `1086` CrowPanel P4, `1089` price tag, `1094` seat display, `1128` connects itself, `1138` kiosk), so the schema floor of a firmware is the highest of those it uses; each is at or below the app's `requiredSchemaVersion` (1197) | `supabase/migrations/`, `lib/core/devices/device_code.dart` | an app that does not know a board's profile refuses its code (`devicePairingRefusedProfile`: update the app) | a code without an id or secret hash is not connectable: the board needs the new firmware (`devicePairingNeedsFirmware`) |

What this table does **not** contain, because it does not exist in the
code today: a **catalogue version of a stored setup journey** (the journey
stores answers and an edit counter, not the catalogue they answered), a
**recipe** with a version, a **versioned proposal**, and a **compatibility
number**. The first three arrive with the studio (v3) and are rows of this
table from the day they land; the fourth with K1.

Three policies are in the code today: refuse on any difference, degrade to
a safe reading, and default silently. The third is not allowed (rule 5):
the rows marked so are the list K3 converts. The rows that refuse on any
difference (a bookings page, the inbox pages, the accounting snapshot)
keep doing so: an exact match is the contract of a page the app does not
tolerate in part.

### 6. The v2.2 producers
Each of these adds a shape an older app meets. Each reuses a contract above
rather than getting a global number; the versions that exist today:

| Producer | What exists today | Version carrier |
|---|---|---|
| commercial lines with a frozen snapshot (#4162) | the snapshot reader | `version` in the snapshot, refuse on another |
| a standalone invoice from a source (#4165) | the command interface `StandaloneInvoiceCommands`, `lib/features/money/domain/standalone_invoice.dart` | none of its own; its wire shape is a function (rule 2) |
| a sent or accepted quote revision (#4166) | `revision` and `draft_version` on `QuoteRevision`, `lib/features/money/domain/customer_quote.dart` | `revision` is a content revision; `draft_version` an edit counter that reads as 1 when missing, which K3 lists |
| an optional billing-purpose binding (#4164) | does not exist yet in `lib/` or `supabase/migrations/` | an optional parameter with a default (rule 2) |
| Me's business finance projection per installation (#4167) | does not exist yet | the personal export's `version` governs a stored copy; a live read has none yet |
| stock receipts, movements and returns (#4161, #4171, #4172) | receiving commands in `lib/features/stock/` | none of their own: server functions, rules 2 and 3 |

A new producer adds its own row to section 5 in the same pull request.

### 7. Where each concept lives today
- built against, and the comparison `compareSchema`: `lib/core/instance/schema_compatibility.dart`
- reading an installation's number: `lib/core/backend/schema_version.dart`
- the gate: `lib/app/schema_gate.dart`
- the instance doctor: `lib/core/instance/instance_doctor.dart`
- per-feature "since": `lib/features/workspace/domain/feature_operation.dart`
- the feature manifest and the server's feature registry: `lib/features/workspace/domain/feature_manifest_*.dart`, `feature_registry_sql.dart`
- the server's catalogue: `assets/instance/contract.txt`
- the instance bundle: made by `packages/deskilo_asset_gzip`, read by `lib/core/instance/instance_bundle_asset.dart`
- the promise to operators: `docs/guides/OPERATIONS.md`, "Version compatibility". This record replaces that table's reasoning; the table now points here and says what is supported today

## Consequences
- Nothing changes at runtime. The leaves build it in order: K1 (#3726)
  the installation's floor and the app's compatibility number; K2 (#3729)
  what each feature needs; K3 (#3730) the tolerant-reading lint and the
  rows marked silent above; K4 (#3731) the `-- apps:` lint and the proof
  from the last released app; K5 (#3732) the release train looking at the
  installation and the support window.
- The support window (how long an app version stays accepted, including the
  slowest store) is a parameter of the installation, not a constant (K5).
  The first floor above "lowest" waits a support window after the first
  app that reads the floor is available on a channel.
- Out of scope: how many members use an app that cannot show a feature (the
  device's app version is a privacy decision first), automatic application
  of migrations to production, and downgrades.

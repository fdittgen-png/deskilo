# Task recorder file formats

The task recorder (#1865) writes and reads three local file formats. All
three are read through one validator each, are untrusted when they come
from a file, and never carry an account, a workspace, a server address,
a token, a request id or a value somebody typed.

| File | Format id | Version | Reader |
|---|---|---|---|
| `*.json` (a recording) | `deskilo.task-recording` | `schema_version` 4, or 3 without a page of one record (reads 1 to 3) | `lib/features/task_recorder/domain/task_recording_codec.dart` (`decodeRecording`) |
| `*.deskilo-task.zip` (a task package) | `deskilo.task-package` | `package_version` 1, or 2 with a storyboard | `lib/features/task_recorder/package/task_package.dart` (`readTaskPackage`) |
| `deskilo-guide.json` (a guide draft) | `deskilo.task-guide` | `schema_version` 4, or 3 without anything new in 4 (reads 1 to 3) | `packages/deskilo_task_recording/lib/guide_codec.dart` (`decodeGuideText`), bound to the app's actions and pages in `lib/features/task_recorder/guide/app_guides.dart` |

The core that writes and reads a recording and a guide is
`packages/deskilo_task_recording`, and what a person sees of a guide or a live
recording is `packages/deskilo_task_guide_ui`; neither knows DesKilo.

## The recording

A recording is a list of steps, each naming a **registered** surface,
action and (for a command) outcome from
`lib/app/recorder_actions.dart` (`action_contract_version` 1). Payload
values are categories from the finite vocabulary in
`domain/safe_payload.dart`; anything else is the placeholder
`withheld`. What records is the package's `RecorderController`, bound to the
app's actions, pages and log in `application/app_recorder.dart`. Times are
milliseconds since the recording started. A
command is recorded as an `attempted` step with a recording-local alias
(`op1`, `op2`, …) *before* the command runs; its outcome
(`confirmed`, `pending`, `refused`, `outcome_unknown`) answers that
alias. `kind` is `source` or `edited`; an edited copy names its source
by `source_digest` (SHA-256 of the source's segments, steps and end) and
keeps each step's original `source_seq`. `completeness` is `complete`,
`partial` or `interrupted`; a recording may claim less than it earned,
never more.

Unknown keys are refused anywhere. A step naming an action this build
does not know is kept as an `unrecorded` step without payload, and the
recording reads as a transcript only (not runnable).

### Form references (schema 3)

Every newly captured step has a `page`: a registered static route or one of the
four `/me?tab=…` destinations. A control's `target` is additional to its page.
Notes, gaps, protected-screen markers and results also carry a page. A delayed
result keeps the page of its command; a navigating click keeps its source page.
References survive storage, export and editing even if navigation steps are
removed. If the recorder cannot identify the form, it ends with
`reference_missing` and a visible explanation before saving an unlinked step.
Schema-3 imports with missing or invalid page references are refused.

Legacy schema-1 and schema-2 recordings remain readable. Their compiled guides
must resolve every destination from known context or be repaired in the editor
before playback.

### Pages of one record (schema 4)

A `page` may be the route pattern of one record's page, such as
`/money/quotes/:id`. The rule is the pattern the router matched, when it is one
of the registered routes (`uiRoutes`); there is no second list of such pages.
The pattern says that a quote was open and never which one: no id, no query and
no name of the record is in a recording, a guide, an export or the log.

A recording states the oldest schema that can hold it: 4 with a page of one
record, else 3. Its digest therefore stays the same. A file that states schema 3
or older and holds such a page is refused.

### Values (since schema 2, opt-in)

A recording keeps no value by default: a field change says which field,
never what was typed. A person may start a recording with **Capture values
(for issue reports)** — a switch on the start screen, off every time, never
remembered. Such a recording is written with
`"values_mode": "captured"`, and its action steps may carry `values`: a map
of short names to **typed** values (`domain/step_values.dart`):

| JSON | Kind |
|---|---|
| a string (≤ 240 characters, no control characters) | text |
| a number | number (a numeric field's text, a quantity) |
| `true` / `false` | the state a switch, checkbox or chip was left in |
| `{"redacted": true, "length": n}` | something was entered and is **not kept** |

What is read: a text field's text when the person changed it and goes on from
it; a switch, checkbox or chip's state after its tap; the day, period, resource and window of the
booking seams. What is **never** kept, with the switch on or off: a field that
hides what is typed (`obscureText`), and a field whose autofill hint, key or
label says it holds a credential, a payment identifier, a tax or national
identifier, or personal contact data (e-mail, phone, address, a person's own
name) — it is recorded as `redacted` with only its length. A file cannot
carry more than the recorder would have kept: `values` without
`values_mode`, `values_mode` in a schema-1 file, a value of another shape, or
more than 16 entries per step is refused (`unsafePayload` / `inconsistent`).
An older build refuses a newer schema by design. Saving or sharing a
recording that holds values asks for a confirmation first; the readable
transcript and the Word document list the values. See ADR 0037.

Limits (`RecordingLimits`): 500 steps, 512 KiB, 30 minutes, 50
segments, 8 prerequisites, title 120 and note 500 characters.

## The task package

`<name>.deskilo-task.zip` contains exactly:

| Path | Required | What |
|---|---|---|
| `manifest.json` | yes | format, `package_version`, product, the recording's summary (`schema_version`, `action_contract_version`, `kind`, `completeness`) and the size and SHA-256 of every other file, plus the maker's `claims` |
| `recording.json` | yes | the recording above, byte for byte the plain export |
| `transcript.md` | no | the steps as readable text in the maker's language |
| `storyboard.json` | no (version 2) | the reviewed storyboard's decisions (`deskilo.task-storyboard-review` version 1): per recorded step, its order, omitted, caption, duration, redactions and approval, and the recording revision they were made for |
| `media/<name>.(png\|jpg\|jpeg\|webp\|mp4\|webm\|vtt)` | no | approved images, video and captions, each listed in the manifest |

A checksum says a file is the one the manifest listed — not who made it,
not that it is true, not that anybody may use it. `claims` (at most 8
lower-case keys, 200 characters each) are shown as what the file says
and grant nothing; every import is a private, untrusted draft.

Reading is fail-closed: the package is refused when it is larger than
64 MiB, not a zip, has more than 64 entries, has any path outside the
table above (so traversal, absolute, drive or UNC paths, backslashes,
upper case, non-ASCII names, nested archives and scripts are refused),
a duplicate entry, a symbolic link, an encrypted entry, a compression
other than stored or deflate, an entry whose inflated size passes its
cap (1 MiB for text, 48 MiB for media, 96 MiB in all — counted while
inflating, so a forged size or a zip bomb stops at the cap), inflated
bytes that differ from the declared size, an unlisted, missing or
altered file, a manifest that disagrees with its recording, or a
recording the recording validator refuses. Errors are fixed codes; a
file name from the package is never echoed or used as a path.

The same recording always packs to the same bytes (fixed timestamps).

The storyboard itself is not copied: reopening a package derives it again
from the recording and replays the decisions through the storyboard's own
edit rules (a redaction still withdraws an approval, an approval only
lands on a drawn illustration). A review made for another recording
revision is set aside, not applied. The approved illustrations travel as
`media/frame-<step>.png`, listed in the manifest like any media.

## The guide draft

Steps are `instruction`, `perform` (a registered action; for a command,
`expected_outcomes` from that action's outcomes) and `manual`. A
command step may carry one level of `recovery` steps. There are no
jumps, loops, expressions or scripts. Limits (`GuideLimits`): 100 steps,
5 recovery steps, 500 characters of text, 256 KiB.

Schema 3 adds an optional `destination` to every kind of guide step, including
instructions, manual steps and recovery. It is a registered page or one of the four `/me?tab=…` destinations. The validator rejects external
URLs, arbitrary query parameters and record IDs. Compilation carries each
recorded step's explicit page, including its Me tab. Existing guides derive their page from their
preceding navigation or registered screen action.

Schema 4 adds two things. A `destination` may be the pattern of one record's
page. A perform step for a command may carry an `anchor`: the control that was
tapped just before the command, which the ring points at while the step waits. A
guide with neither is written as schema 3; a file that states 4 and has neither
is read all the same.

What the player shows, its pane, its circle and its ring, and the layer that
places them come from `packages/deskilo_task_guide_ui`; the app gives the layer
its words, its pages, its router and its session (`presentation/guide_host/`).

The player compares the pattern with the page on top. While a record of the kind
is open, "Show me" stays on it, and another page of the same record opens for
that record. While none is open, the pane asks for it ("Open the quote you
mean.") and its button opens the list. The kind and, where the list does not lie
above the page's address, the list come from the page catalogue
(`AppPageCatalogue` in `domain/page_catalogue.dart`), which reads the coverage
manifest and answers the package's `PageCatalogue`. It also says
what a page is called, which page a surface is on and which control an action is
done with. Before the
player leaves a page it asks through `LeaveGuards.leave`, also on a page without
a guard of its own when somebody typed in a field.

Of a refused command and its repetition (the same action, control and page) the
compiler keeps the last attempt; the refused one goes, with the taps that led to
it and were made again. A recording may compile to more than 100 steps: the app
then asks which ones the guide takes, and the recording keeps them all.

The draft editor lets authors change each destination and preview that step on
the live form. Starting a draft with missing destinations keeps it in the editor;
a library guide that needs destinations opens there for repair. The session
also refuses unresolved main or recovery steps at its start boundary. Window
open/close observations stay in the recording but are not standalone guide
instructions; the initiating control is the useful step. On the live
guide, **Open & highlight** remains available on the destination page and after
leaving it. It navigates between Me and Workspace, scrolls a mounted control into
view and repeats its highlight. **All steps** links to individual steps without
marking intervening work done. In-flight commands keep their current step until
the answer arrives. Dialogs and controls requiring a prior choice are opened by
following those preceding steps; a link never submits a form or invents a record.
Switching the active account (or installation) pauses the guide; entering Me
or another workspace does not (#2313): a recording and a guide follow the
person through Me and every space as one task, since steps name pages and
controls, never a workspace. The minimised guide's circle opens a menu of the
pane's actions (open the guide, Open & highlight, go to page, Done, Skip,
Back, Resume, Stop).

## Versioning

* Adding an action, an outcome, a surface, a payload field or a value
  keeps every version number: older readers keep such steps as
  unrecorded/transcript-only.
* Removing or changing the meaning of an identifier bumps
  `action_contract_version`; identifiers are never reused.
* A structural change to a file bumps its `schema_version` /
  `package_version`. Readers refuse a newer version than they know.
* The shared fixtures in `test/features/task_recorder/fixtures/` are
  produced by the real recorder and pinned byte for byte
  (`recording_fixtures_test.dart`); regenerate them with
  `UPDATE_RECORDER_FIXTURES=1` when the producer changes on purpose.

## Where the tools are

* Recording, review, JSON and package export: Help → *Record this task*,
  the drawer's or Me → Account's *Record a task* (`/task-recorder`,
  needs the workspace feature `taskRecorder`).
* The local workbench, with no account: Help → *Open a task file*
  (`/task-workbench`). It opens a recording or a package, edits a
  private copy, saves it again, reviews the storyboard, makes the
  registered outputs (Word, silent MP4 where supported, and WebVTT captions) and creates a guide draft.
* Registering a new output: implement `TaskOutputGenerator`
  (`package/task_output.dart`) and add it to
  `export/output_registry.dart`.
* Recording a new form: give every control a `ValueKey<String>` and
  guard its commands with `runGuarded`: the generic layer then records
  it (below). For precise steps (categories such as a period or a
  refusal reason), name its surface, actions and outcomes in the
  feature's own `domain/`, add them to the list of all in
  `lib/app/recorder_actions.dart`, call `taskObserver.step` /
  `taskObserver.attempt` (`lib/core/observe/task_observer.dart`) at the
  callbacks that already exist, classify its route in
  `domain/coverage_manifest.dart` (recorded, excluded with its
  protected category, or planned with its owner) with the message key of
  the page's title, or a guide calls it "another page". Say there, in the
  feature's `domain/`, the `page` of the surface and the `control` and
  `ask` of an action a guide points at, and add words for the
  new identifiers in `presentation/recorder_labels.dart`; a seam wins
  over the generic layer for the same tap or command.
* Offline: in a browser, the workbench's *Keep it on this device* card
  registers `web/task_tool_sw.js` and verifies a complete, hashed build
  snapshot before reporting readiness. Online requests remain network-first;
  only manifest-listed assets can be served offline, never backend responses.
  A failed update preserves the previous complete snapshot. Removal waits
  for cache deletion. Browser storage eviction revokes readiness.
  Build with `--no-web-resources-cdn`, then run
  `dart run tool/task_tool_manifest.dart` (included in the web workflow). The installed web app also offers the workbench as a
  shortcut. On a native build the app is already local.

## The generic layer (#2142)

On every screen that is neither protected nor the recorder's own, the app notes
the steps below while a recording is live. How they are read off the screen is in
`packages/deskilo_task_guide_ui` (`ControlCapture`); `presentation/ui_capture.dart`
gives it the app's names, words, actions, recorder and log, and reports commands and
windows to it from the app's one observer. The bar with pause, resume and stop is
the package's `RecordingBar`; which page is protected,
`presentation/widgets/recording_indicator.dart` decides. That live layer comes over
the app when the recorder is opened or a guide starts (`presentation/recorder_gate.dart`) and
stays until the app ends.

In a browser the whole recorder is a download of its own, fetched at that moment.
`presentation/recorder_gate.dart` is the one file that fetches it. What the app may
reach without it is a short list in
`test/features/task_recorder/recorder_gate_test.dart`; its test follows the imports
from `lib/main.dart` and names the way to any other file of the recorder.

| Step | Named by | Never |
|---|---|---|
| `ui.open_screen` | the route PATTERN (`/member/:memberId`), and its bar's title when that is one of the app's messages | the path, an id, a query |
| `ui.tap` | the control's string key — a literal of the source, or its pattern with the dynamic parts as `{}` (`perm-{}-{}`) — and the first app message it shows | coordinates, text that is not an app message |
| `ui.commit_field` | the field's key and its decoration's label, when the person changed its text and goes on from it | the value — unless the recording captures values (schema 2), and then never a hidden or sensitive field's |
| `ui.command` (+ result) | the literal `message:` of its `runGuarded` call; the result is done, pending (held for validation), refused (with its category) or unknown | the error text, the data sent |
| `ui.open_window` / `ui.close_window` | — (a dialog, sheet or menu on the root navigator) | its contents |

The names come from `domain/ui_vocabulary.g.dart` and
`presentation/ui_labels.g.dart`, generated by
`dart run tool/recorder_vocabulary.dart` (`--report` also prints how
many controls have no key, per feature). A key, message or label the
lists do not know is recorded as a gap (*an unnamed control*), never as
raw text, so a list that lags the source is safe. Labels are stored as
message KEYS and shown back in the reader's language. Reading a file,
an older build drops a generic name it does not know rather than
refusing the file. `test/lint/recorder_keys_test.dart` keeps the
number of unkeyed controls falling.


## Operational boundaries

A guide completes a command only from that attempt's result token. Duplicate,
unrelated, previous-run and pre-pause results cannot complete a new attempt.
Guide edits use atomic replacement, preserving the saved version on failure.
Unnamed, unknown and dynamic identity-pattern controls become manual steps;
authors should explain them before sharing. Manual means acknowledged, not
verified. Multiple matching controls produce no arbitrary pointer.

Booking/calendar, roles/validation and generic safe capture remain available.
Protected screens remain manual/excluded; planned semantic adapters and
workspace/global publication are not supplied by generic capture/file sharing.
Physical-device and stock-reader qualification remain separate release evidence.
`node tool/web/task_offline_probe.mjs` tests the real worker in fresh Chromium:
offline reopening, corrupt updates, eviction, backend exclusion and removal.

## Who words a recorded target (#4158)

A step is stored as identifiers; `presentation/recorder_labels.dart` is where
they become sentences, and the recorder words almost all of them itself. The
target of a validation-rule step is an event type, whose wording belongs to the
events feature, so the recorder does not import it: it owns a small read-only
contract, `RecorderTargetVocabulary` (`labelOf(l10n, action, target)`: a label,
or null for a target it does not describe), and the app composes the events
implementation (`lib/app/recorder_target_wiring.dart`, `EventTargetVocabulary`,
over the canonical `eventTypeLabel`) into `recorderTargetVocabularyProvider` in
`main`, the Demo scope and the test helper. There is no default: a scope that
shows or exports a recording without composing it fails loudly. The recorded
action and target strings, the package format and the default-rule and
unknown-target fallbacks are unchanged. Pure transcript functions take the
vocabulary explicitly (`stepText`, `recordingTranscript`,
`recordingExportBytes`); widgets read the provider. Evidence:
`test/features/task_recorder/target_vocabulary_test.dart`. The recorder has no
import of the events feature, and `events <-> task_recorder` is no longer a
mutual pair; the larger cycles (workspace, money, plan, reservations) are
untouched and the whole graph is not claimed acyclic.

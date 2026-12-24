# deskilo_task_recording

The semantic task-recording core (#2593). Pure Dart, `publish_to: none`.
The host supplies an `ActionRegistry` and, for guides, a `PageCatalogue`;
nothing here knows an application.

## What is in the package

- Immutable step, segment and completeness models, the bounded codec and
  decoder, the minimization mechanism (`task_recording*.dart`,
  `safe_payload.dart`, `step_values.dart`, `recording_edit.dart`).
- The recorder's lifecycle, `RecorderController` (`recorder_controller.dart`):
  start, pause, resume, stop, discard, the limits, and one ordered queue of
  writes. It observes and never governs.
- The writer and sink contracts (`recording_sink.dart`).
- The versioned catalogue types (`action_catalogue.dart`).
- The guide model and its state machine (`task_guide.dart`, `guide_run.dart`).
- What makes, reads and changes a guide: the compiler from a recording
  (`guide_compiler.dart`), the codec and validator (`guide_codec.dart`), the
  page and the control of a step (`guide_destination.dart`) and the author's edits
  (`guide_edits.dart`).
- The question which pages a guide may name and which one can be opened for a
  step, `PageCatalogue` (`page_catalogue.dart`).
- The question whether a guide's command may be done now, `ReplayAuthorizer`
  (`replay.dart`).
- The log a fault of the recorder is noted in, `TaskLog` (`task_log.dart`).

Not in the package: every surface, action, outcome, page and payload name, and
every user-facing string.

## Format and API versions

| Thing | Constant | Value | Rule |
|---|---|---|---|
| Recording format | `taskRecordingFormat` | `deskilo.task-recording` | marker every encoded recording starts with |
| Recording schema | `taskRecordingSchemaVersion` | 3 | 3 = safe page reference on every step; 2 = opt-in typed values; 1 = legacy. Older schemas stay readable; the writer picks the lowest schema that holds the content (`schemaVersionOf`). |
| Guide format | `taskGuideFormat` | `deskilo.task-guide` | marker of an encoded guide |
| Guide schema | `taskGuideSchemaVersion` | 4 | newest version this build writes and reads; 1 to 3 read unchanged, and a guide without anything new in 4 is written as 3 |
| Action version | `ActionSpec.version` | per action, default 1 | a recording or guide names the version it was made against; an unknown action keeps a file readable but not runnable |
| Package | `pubspec.yaml` | 0.1.0 | not published; a breaking change to a public type or a schema bump is a minor bump while 0.x |

A schema is only ever raised, never reinterpreted. A new field is optional
for older readers or the schema number goes up.

## Host adapter obligations

A host that binds this package must:

1. Build one `ActionRegistry` with every surface, action (with its version),
   outcome and payload vocabulary it records. Nothing outside the registry is
   captured; an unknown name is dropped, never stored. Say of the actions any
   screen may report what they stand for (`ActionSpec.generic`), which
   commands a screen reports in place of their press
   (`ActionSpec.replacesPress`), and which word stands for a control without a
   name (`unnamedControl`): a guide is made from these.
2. Provide a `RecordingWriter` that is bounded and never blocks the caller:
   a failed or stalled write costs completeness, never the user's action.
3. Provide a `ReplayAuthorizer` that answers from the CURRENT account,
   membership, rights, feature and workspace at the moment of the question.
   A recording or a guide is never a permission.
4. Let the person run the command itself, with its own confirmation and its
   own server-side checks, and tell the `GuideRun` its actual outcome. The
   package never runs a command, and an unknown outcome is never taken for a
   success.
5. Implement `PageCatalogue` from the list of its own pages, and hand it with
   the registry to the recorder, the codec, the compiler and the edits. A page it does not
   hold is never written into a guide. A refused file is told to the host
   (`onRefused`), which decides where to note it.
6. Make the `RecorderScope` of an account itself, as a digest and never an id,
   and tell the recorder when it changes (`scopeChanged`). Hand in a `TaskLog`
   to see what went wrong; without one the recorder keeps silent.

The neutral host in `example/inspection_checklist.dart` does 1, and its test
2 with a writer in memory. That test, `test/guide_run_test.dart` (4),
`test/guide_logic_test.dart` (5) and `test/recorder_controller_test.dart` (2,
5 and 6) are the executable form of this list; for 3
it is the app's `guide_replay_revalidation_test.dart`.

## Dependencies and licence

Runtime: `crypto` (BSD-3-Clause) and `meta` (BSD-3-Clause). Dev: `lints`,
`test` (BSD-3-Clause). No Flutter, no `package:deskilo`, no path dependency;
`test/independence_test.dart` pins this. The package is part of the
repository and carries its licence (AGPL-3.0-or-later, see the root
`LICENSE` and `LICENSE-EXCEPTIONS.md`); every source file has the SPDX line.

## Independent evidence

The package resolves, analyzes and tests without the app. CI runs, in this
directory (`.github/workflows/quality.yml`, step "Tests of the task
recording package"):

```
dart pub get && dart analyze --fatal-infos && dart test
```

Recorded at C3: `dart pub get` resolved 50 packages in the package alone,
`dart analyze --fatal-infos` reported no issues, `dart test` passed.

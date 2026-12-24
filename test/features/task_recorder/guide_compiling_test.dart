// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a recording becomes: a refused command and its repetition are one
// step, a command knows its button, and a long recording loses nothing.
import 'package:deskilo/features/task_recorder/application/recorder_controller.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/page_catalogue.dart';
import 'package:deskilo/features/task_recorder/guide/guide_codec.dart';
import 'package:deskilo/features/task_recorder/guide/guide_compiler.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import 'fixtures/guide_player_app.dart';
import 'fixtures/recording_fixtures.dart';

/// Another control of the form than its button.
const otherKey = switchKey;

/// A guide compiled from what [act] does in a recording.
Future<TaskGuide> compiled(void Function(RecorderController r) act) async {
  final recorder = fixtureController(
    RecorderStore(
      backend: MemoryRecorderLogBackend(),
      namespace: canaryNamespace,
    ),
    StepClock(),
  );
  await recorder.start(scope: canaryScope);
  recorder.setPage('/members');
  act(recorder);
  return compileGuide((await recorder.stop())!);
}

/// Presses [key], whose command [message] is answered by [outcome].
void send(
  RecorderController r,
  String outcome, {
  String key = buttonKey,
  String? message,
}) {
  r.record(RecorderActions.uiTap, target: key);
  final token = r.attempt(
    RecorderActions.uiCommand,
    target: message ?? formCommand,
  );
  r.outcome(token, outcome);
}

/// The actions and the controls of [guide], in order.
List<(String?, String?)> asked(TaskGuide guide) => [
  for (final s in guide.steps) (s.action, s.target),
];

void main() {
  const refused = RecorderOutcomes.commandRefused;
  const done = RecorderOutcomes.commandDone;

  test('R13 a refused command and its repetition are one step', () async {
    final guide = await compiled((r) {
      send(r, refused);
      r.record(RecorderActions.uiCommitField, target: fieldKey);
      send(r, refused);
      send(r, done);
    });
    expect(asked(guide), [
      (RecorderActions.uiCommitField, fieldKey),
      (RecorderActions.uiTap, buttonKey),
      (RecorderActions.uiCommand, formCommand),
    ]);
    expect(guide.steps.last.recovery, hasLength(1));
  });

  test('R13 the way to the refused button is not asked for twice', () async {
    final guide = await compiled((r) {
      r.record(RecorderActions.uiTap, target: otherKey);
      send(r, refused);
      r.record(RecorderActions.uiTap, target: otherKey);
      send(r, done);
    });
    expect(asked(guide).where((s) => s.$2 == otherKey), hasLength(1));
  });

  test('R13 two commands that both succeeded stay two steps', () async {
    final guide = await compiled((r) {
      send(r, done);
      send(r, done);
    });
    expect(
      guide.steps.where((s) => s.action == RecorderActions.uiCommand),
      hasLength(2),
    );
  });

  test('R13 a refusal that nobody repeated, or another command after it, '
      'stays', () async {
    final guide = await compiled((r) {
      send(r, refused);
      send(r, done, message: uiCommandMessages.elementAt(1));
    });
    expect(
      guide.steps.where((s) => s.action == RecorderActions.uiCommand),
      hasLength(2),
    );
  });

  test('R20 a command points at the control tapped just before it', () async {
    final guide = await compiled((r) => send(r, done));
    expect(pageCatalogue.controlOf(guide.steps.last), buttonKey);
    final read = decodeGuideText(encodeGuideText(guide)).guide!;
    expect(pageCatalogue.controlOf(read.steps.last), buttonKey);
  });

  test('R20 a command without a tap before it points at nothing', () async {
    final guide = await compiled((r) {
      r
        ..record(RecorderActions.uiTap, target: buttonKey)
        ..annotate('Wait')
        ..outcome(
          r.attempt(RecorderActions.uiCommand, target: formCommand),
          done,
        );
    });
    expect(pageCatalogue.controlOf(guide.steps.last), isNull);
  });

  testWidgets('R20 the ring stands on the button of the waiting command', (
    tester,
  ) async {
    final guide = await tester.runAsync(() => compiled((r) => send(r, done)));
    final c = await pumpPlayer(tester);
    c.read(guideSessionProvider.notifier).start(guide!);
    await settleGuide(tester);
    await tester.tap(find.byKey(const ValueKey('guide-host-skip')));
    await settleGuide(tester);
    expect(find.byKey(const ValueKey('guide-host-ring')), findsOneWidget);
    await endPlayer(tester, c);
  });
}

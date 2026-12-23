// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recording with more steps than a guide takes: the person is told how
// many there are, chooses, and the recording keeps them all.
import 'package:deskilo/features/task_recorder/data/guide_store.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/presentation/screens/task_wizard/task_wizard_add_guide.dart';
import 'package:deskilo/features/task_recorder/presentation/widgets/guide_steps_choice.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import '../../helpers/pump_app.dart';
import 'fixtures/recording_fixtures.dart';

/// A finder by the key of a control.
Finder keyed(String key) => find.byKey(ValueKey(key));

/// A stored recording of [count] notes, read back from [store].
Future<StoredRecording> longRecording(RecorderStore store, int count) async {
  final recorder = fixtureController(store, StepClock());
  await recorder.start(scope: canaryScope);
  recorder.setPage('/members');
  for (var i = 0; i < count; i++) {
    recorder.annotate('note $i');
    await Future<void>.delayed(Duration.zero);
  }
  await recorder.stop();
  return (await store.list()).single;
}

/// Shows a button that makes a guide of [stored] and presses it.
Future<GuideStore> pressMake(
  WidgetTester tester,
  RecorderStore recordings,
  StoredRecording stored,
) async {
  final guides = GuideStore(
    backend: MemoryRecorderLogBackend(),
    accountNamespace: canaryNamespace,
  );
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          key: const ValueKey('make'),
          onPressed: () => makeGuide(context, ref, stored),
          child: const Text('make'),
        ),
      ),
    ),
    overrides: [
      guideStoreProvider.overrideWithValue(guides),
      recorderStoreProvider.overrideWithValue(recordings),
    ],
  );
  await tester.tap(keyed('make'));
  await tester.pumpAndSettle();
  return guides;
}

void main() {
  RecorderStore newStore() => RecorderStore(
    backend: MemoryRecorderLogBackend(),
    namespace: canaryNamespace,
  );

  testWidgets('R16 more than 100 steps: the person chooses which the guide '
      'takes', (tester) async {
    final recordings = newStore();
    final stored = (await tester.runAsync(
      () => longRecording(recordings, 130),
    ))!;
    final guides = await pressMake(tester, recordings, stored);
    expect(find.textContaining('130'), findsOneWidget);
    expect(find.text('100 steps chosen'), findsOneWidget);

    await tester.tap(keyed('guide-steps-none'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(keyed('guide-steps-take')).onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(
      keyed('guide-steps-g130'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(keyed('guide-steps-g130'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('guide-steps-take'));
    await tester.pumpAndSettle();

    final kept = (await guides.list()).single.guide;
    expect(kept.steps.map((s) => s.text), ['note 129']);
    expect((await recordings.list()).single.recording!.steps, hasLength(130));
  });

  testWidgets('R16 deciding against it makes no guide and keeps the '
      'recording', (tester) async {
    final recordings = newStore();
    final stored = (await tester.runAsync(
      () => longRecording(recordings, 101),
    ))!;
    final guides = await pressMake(tester, recordings, stored);
    await tester.tap(keyed('guide-steps-cancel'));
    await tester.pumpAndSettle();
    expect(await guides.list(), isEmpty);
    expect((await recordings.list()).single.recording!.steps, hasLength(101));
  });

  testWidgets('R16 every way to a guide passes the same choice', (tester) async {
    late BuildContext page;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const Scaffold();
        },
      ),
    );
    final guide = TaskGuide(
      actionContractVersion: actionContractVersion,
      steps: [
        for (var i = 1; i <= 3; i++)
          GuideStep(id: 'g$i', kind: GuideStepKind.instruction, text: 'note $i'),
      ],
    );
    final chosen = guideWithinLimit(
      page,
      guide,
      limits: const GuideLimits(maxSteps: 2),
    );
    await tester.pumpAndSettle();
    await tester.tap(keyed('guide-steps-g1'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('guide-steps-take'));
    await tester.pumpAndSettle();
    expect((await chosen)!.steps.map((s) => s.id), ['g2']);
    expect(await guideWithinLimit(page, guide), same(guide));
  });

  testWidgets('R16 100 steps make a guide without a question', (tester) async {
    final recordings = newStore();
    final stored = (await tester.runAsync(
      () => longRecording(recordings, 100),
    ))!;
    final guides = await pressMake(tester, recordings, stored);
    expect(keyed('guide-steps-choose'), findsNothing);
    expect((await guides.list()).single.guide.steps, hasLength(100));
  });
}

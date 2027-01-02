// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No edit of a guide is lost (R14, R15, R17, R18, R24): the editor asks
// before it is left, trying a guide keeps its draft open, each change has a
// way back, and the lists say what could not be read.
import 'package:deskilo/app/recorder_target_wiring.dart';
import 'package:deskilo/core/ui/unsaved_changes_guard.dart';
import 'package:deskilo/features/task_recorder/data/guide_store.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/presentation/screens/task_wizard_screen.dart';
import 'package:deskilo/features/task_recorder/presentation/start_guide.dart';
import 'package:deskilo/features/task_recorder/presentation/widgets/guide_step_card.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import 'fixtures/guide_player_app.dart';
import 'fixtures/recording_fixtures.dart';

const _recording = '0123456789abcdef0123456789abcdef';

/// A storage whose list can fail.
class _FailingBackend extends MemoryRecorderLogBackend {
  bool fails = false;

  @override
  Future<List<String>> keys(String prefix) async {
    if (fails) throw StateError('storage closed');
    return super.keys(prefix);
  }
}

typedef _Harness = ({
  ProviderContainer container,
  GuideStore guides,
  _FailingBackend backend,
  GoRouter router,
  String id,
});

Finder _key(String key) => find.byKey(ValueKey(key));

GuideStep _note(String id, String text) => GuideStep(
  id: id,
  kind: GuideStepKind.instruction,
  text: text,
  destination: '/members',
);

final TaskGuide _guide = guideOf([
  _note('g1', 'Look here'),
  _note('g2', 'Then there'),
  commandStep('g3'),
]);

/// The wizard on top of a home page, with one guide in the library.
Future<_Harness> _pump(
  WidgetTester tester, {
  double width = 900,
  bool recorded = false,
  bool fails = false,
}) async {
  tester.view.physicalSize = Size(width, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final backend = _FailingBackend();
  final guides = GuideStore(backend: backend, accountNamespace: canaryNamespace);
  final id = await guides.add(_guide);
  backend.fails = fails;
  final recordings = recorded
      ? (await recordFixture(BookingJourney.planConfirmed)).backend
      : backend;
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...recorderTargetsFromApp,
      recorderStoreProvider.overrideWithValue(
        RecorderStore(backend: recordings, namespace: canaryNamespace),
      ),
      guideStoreProvider.overrideWithValue(guides),
      recorderScopeProvider.overrideWithValue(canaryScope),
      taskRecorderAvailableProvider.overrideWithValue(true),
      guideReplayFactsProvider.overrideWithValue(null),
    ],
  );
  addTearDown(container.dispose);
  Widget page(String name) => Scaffold(body: Text(name));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page('home page')),
      GoRoute(path: '/members', builder: (_, _) => page('members page')),
      GoRoute(path: '/wizard', builder: (_, _) => const TaskWizardScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  router.push<void>('/wizard').ignore();
  await tester.pumpAndSettle();
  return (
    container: container,
    guides: guides,
    backend: backend,
    router: router,
    id: id,
  );
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Opens a row of the wizard by its start: on a narrow page its buttons reach
/// over the middle.
Future<void> _open(WidgetTester tester, String key) async {
  await tester.tapAt(tester.getTopLeft(_key(key)) + const Offset(24, 24));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The steps in the editor, from top to bottom.
List<String> _order(WidgetTester tester) {
  double top(String id) => tester.getTopLeft(_key('guide-step-$id')).dy;
  return ['g1', 'g2', 'g3', 'g4']
      .where((id) => _key('guide-step-$id').evaluate().isNotEmpty)
      .toList()
    ..sort((a, b) => top(a).compareTo(top(b)));
}

void main() {
  testWidgets('R14 leaving the editor with changes asks first', (tester) async {
    final h = await _pump(tester);
    await _open(tester, 'task-wizard-guide-${h.id}');
    await _tap(tester, 'guide-optional-g1');
    await _back(tester);
    expect(_key('unsaved-changes-dialog'), findsOneWidget);
    await _tap(tester, 'unsaved-changes-keep');
    expect(_key('guide-step-g1'), findsOneWidget);
    await _back(tester);
    await _tap(tester, 'unsaved-changes-discard');
    expect(_key('guide-step-g1'), findsNothing);
    expect(_key('task-wizard-draft-${h.id}'), findsNothing);
    expect((await h.guides.list()).single.guide.steps.first.optional, isFalse);
  });

  for (final button in ['guide-start', 'guide-preview-g2']) {
    testWidgets('R14 $button keeps the draft with its unsaved changes', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _open(tester, 'task-wizard-guide-${h.id}');
      await tester.enterText(_key('guide-title-field'), 'My own name');
      await _tap(tester, 'guide-optional-g1');
      await _tap(tester, button);
      expect(find.text('members page'), findsOneWidget);
      expect(await LeaveGuards.mayLeave(), isTrue);
      h.router.push<void>('/wizard').ignore();
      await tester.pumpAndSettle();
      await _tap(tester, 'task-wizard-draft-${h.id}');
      expect(find.text('My own name'), findsOneWidget);
      await _tap(tester, 'guide-add-library');
      expect(_key('task-wizard-draft-${h.id}'), findsNothing);
      final kept = (await h.guides.list()).single.guide;
      expect(kept.title, 'My own name');
      expect(kept.steps.first.optional, isTrue);
    });
  }

  testWidgets('R15 a deleted step comes back with Undo', (tester) async {
    final h = await _pump(tester);
    await _open(tester, 'task-wizard-guide-${h.id}');
    await _tap(tester, 'guide-delete-g2');
    expect(_order(tester), ['g1', 'g3']);
    await tester.tap(find.bySubtype<SnackBarAction>());
    await tester.pumpAndSettle();
    expect(_order(tester), ['g1', 'g2', 'g3']);
  });

  testWidgets('R15 steps move by button, and each change has a way back', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _open(tester, 'task-wizard-guide-${h.id}');
    await _tap(tester, 'guide-down-g1');
    expect(_order(tester), ['g2', 'g1', 'g3']);
    await _tap(tester, 'guide-up-g3');
    expect(_order(tester), ['g2', 'g3', 'g1']);
    await _tap(tester, 'guide-optional-g2');
    for (var i = 0; i < 3; i++) {
      await _tap(tester, 'guide-undo');
    }
    expect(_order(tester), ['g1', 'g2', 'g3']);
    await _back(tester);
    expect(_key('unsaved-changes-dialog'), findsNothing);
  });

  testWidgets('R15 a note is added and two steps are joined', (tester) async {
    final h = await _pump(tester);
    await _open(tester, 'task-wizard-guide-${h.id}');
    await _tap(tester, 'guide-note-g1');
    expect(find.byType(GuideTextDialog), findsOneWidget);
    await tester.enterText(_key('guide-text-field'), 'Mind the date');
    await _tap(tester, 'guide-draft-filled-button');
    expect(_order(tester), ['g1', 'g4', 'g2', 'g3']);
    await _tap(tester, 'guide-join-g1');
    await _tap(tester, 'guide-add-library');
    final steps = (await h.guides.list()).single.guide.steps;
    expect(steps, hasLength(3));
    expect(steps.first.text, 'Look here\nMind the date');
    expect(steps.last.isCommand, isTrue);
  });

  testWidgets('R15 the advice after a refusal is edited, added and deleted', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _open(tester, 'task-wizard-guide-${h.id}');
    await _tap(tester, 'guide-advice-edit-g3r1');
    await tester.enterText(_key('guide-text-field'), 'Take another day');
    await _tap(tester, 'guide-draft-filled-button');
    expect(find.text('Take another day'), findsOneWidget);
    await _tap(tester, 'guide-advice-add-g3');
    await tester.enterText(_key('guide-text-field'), 'Ask the office');
    await _tap(tester, 'guide-draft-filled-button');
    await _tap(tester, 'guide-advice-delete-g3r1');
    await _tap(tester, 'guide-add-library');
    final advice = (await h.guides.list()).single.guide.steps.last.recovery;
    expect([for (final a in advice) a.text], ['Ask the office']);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('R15 every control of a step is 48 px at $width', (
      tester,
    ) async {
      final h = await _pump(tester, width: width);
      await _open(tester, 'task-wizard-guide-${h.id}');
      for (final key in [
        'guide-undo', 'guide-up-g3', 'guide-down-g1', 'guide-edit-g1',
        'guide-note-g1', 'guide-join-g1', 'guide-delete-g1',
        'guide-optional-g1', 'guide-preview-g1', 'guide-advice-edit-g3r1',
        'guide-advice-delete-g3r1', 'guide-advice-add-g3', 'guide-start',
      ]) {
        final size = tester.getSize(_key(key));
        expect(size.shortestSide, greaterThanOrEqualTo(48), reason: key);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('R15 the guide takes what the review left in', (tester) async {
    final h = await _pump(tester, recorded: true);
    Future<List<int>> lengths() async => [
      for (final g in await h.guides.list()) g.guide.steps.length,
    ]..sort();
    await _tap(tester, 'task-wizard-make-guide-$_recording');
    final whole = (await lengths()).last;
    await _open(tester, 'task-wizard-recording-$_recording');
    await _tap(tester, 'task-step-toggle-2');
    await _tap(tester, 'task-recording-make-guide');
    await _back(tester);
    await _tap(tester, 'task-wizard-make-guide-$_recording');
    final all = await lengths();
    expect(all, hasLength(4));
    expect(all.where((n) => n == whole), hasLength(1));
  });

  testWidgets('R17 a failed read is said, never shown as "none"', (
    tester,
  ) async {
    final h = await _pump(tester, fails: true);
    expect(_key('task-wizard-no-guides'), findsNothing);
    expect(_key('task-wizard-no-recordings'), findsNothing);
    h.backend.fails = false;
    await _tap(tester, 'task-wizard-guides-retry');
    expect(_key('task-wizard-guide-${h.id}'), findsOneWidget);
    await _tap(tester, 'task-wizard-recordings-retry');
    expect(_key('task-wizard-no-recordings'), findsOneWidget);
  });

  testWidgets('R17 a guide that cannot be read is listed and deleted', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.backend.logs[h.backend.logs.keys.single] = StringBuffer(
      '{"created":1,"guide":{"new":1}}\n',
    );
    h.container.invalidate(myGuidesProvider);
    await tester.pumpAndSettle();
    expect(_key('task-wizard-no-guides'), findsNothing);
    await _tap(tester, 'task-wizard-delete-unreadable-${h.id}');
    expect(h.backend.logs, isNotEmpty);
    await _tap(tester, 'task-wizard-delete-confirm');
    expect(h.backend.logs, isEmpty);
    expect(_key('task-wizard-no-guides'), findsOneWidget);
  });

  testWidgets('R18 a second guide asks which one goes on', (tester) async {
    final h = await _pump(tester);
    GuideRun? run() => h.container.read(guideSessionProvider).run;
    h.container
        .read(guideSessionProvider.notifier)
        .start(guideOf([_note('g1', 'First')]));
    final first = run();
    await _tap(tester, 'task-wizard-start-${h.id}');
    expect(run(), same(first));
    await _tap(tester, 'guide-second-keep');
    expect(run(), same(first));
    await _tap(tester, 'task-wizard-start-${h.id}');
    await _tap(tester, 'guide-second-start');
    expect(run(), isNot(same(first)));
    // Started from the list, it opens its first page as well.
    expect(find.text('members page'), findsOneWidget);
  });

  testWidgets('R18 closing the question leaves the running guide', (
    tester,
  ) async {
    final h = await _pump(tester);
    final wizard = tester.element(find.byType(TaskWizardScreen));
    h.container
        .read(guideSessionProvider.notifier)
        .start(guideOf([_note('g1', 'First')]));
    final first = h.container.read(guideSessionProvider).run;
    final started = startGuide(wizard, wizard as WidgetRef, _guide);
    await tester.pump();
    expect(find.byType(SecondGuideDialog), findsOneWidget);
    await _back(tester);
    expect(await started, isFalse);
    expect(h.container.read(guideSessionProvider).run, same(first));
    expect(find.byType(TaskWizardScreen), findsOneWidget);
  });

  testWidgets('R24 the message about a new guide outlives its page', (
    tester,
  ) async {
    final h = await _pump(tester, recorded: true);
    await tester.tap(_key('task-wizard-make-guide-$_recording'));
    h.router.go('/members');
    await tester.pumpAndSettle();
    expect(_key('task-wizard-guide-added-edit'), findsOneWidget);
    await tester.tap(find.bySubtype<SnackBarAction>());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_key('guide-title-field'), findsOneWidget);
  });
}

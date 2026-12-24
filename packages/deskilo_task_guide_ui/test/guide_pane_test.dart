// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pane shows where the guide is - running, paused, gone through, stopped -
// in the words it is given, and every button tells the host and does nothing
// by itself.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invented_words.dart';

const _order = 'shop.order';
const _ordered = 'shop.ordered';
const _refused = 'shop.refused';

const _workshop = ActionRegistry(
  contractVersion: 1,
  surfaces: [RecorderSurface('shop.store')],
  actions: [
    ActionSpec(
      _order,
      surface: 'shop.store',
      kind: ActionKind.submit,
      outcomes: {_ordered, _refused},
    ),
  ],
  outcomes: [
    OutcomeSpec(_ordered, state: ObservationState.confirmed),
    OutcomeSpec(_refused, state: ObservationState.refused),
  ],
  prerequisites: [],
  safeFields: {},
  acceptsPage: _isPage,
);

bool _isPage(String page) => page == '/store';

/// A guide to read, to order and to check, the last without a page.
GuideRun _run({String? title}) => GuideRun(
  TaskGuide(
    actionContractVersion: 1,
    title: title,
    steps: const [
      GuideStep(
        id: 'g1',
        kind: GuideStepKind.instruction,
        text: 'x',
        destination: '/store',
      ),
      GuideStep(
        id: 'g2',
        kind: GuideStepKind.perform,
        action: _order,
        expectedOutcomes: {_ordered},
        destination: '/store',
        recovery: [
          GuideStep(
            id: 'g2r1',
            kind: GuideStepKind.instruction,
            text: 'x',
            destination: '/store',
          ),
        ],
      ),
      GuideStep(id: 'g3', kind: GuideStepKind.instruction, text: 'x'),
    ],
  ),
  registry: _workshop,
);

Finder _key(String name) => find.byKey(ValueKey('guide-host-$name'));

void main() {
  late List<String> told;
  setUp(() => told = []);

  GuidePane pane(
    GuideRun run, {
    String? pausedFor,
    bool canResume = true,
    bool blocked = false,
    bool targetMissing = false,
    bool targetTwice = false,
    bool recordClosed = false,
    bool showSteps = false,
  }) => GuidePane(
    run: run,
    words: const InventedWords(),
    pageOf: (s) => s.destination,
    entry: run.current?.destination,
    pausedFor: pausedFor,
    canResume: canResume,
    blocked: blocked,
    targetMissing: targetMissing,
    targetTwice: targetTwice,
    recordClosed: recordClosed,
    showSteps: showSteps,
    onToggleSteps: () => told.add('steps'),
    onShowMe: () => told.add('show-me'),
    onOpenStep: (s) => told.add('open ${s.id}'),
    onMinimize: () => told.add('minimize'),
    onBack: () => told.add('back'),
    onSkip: () => told.add('skip'),
    onDone: () => told.add('done'),
    onResume: () => told.add('resume'),
    onStop: () => told.add('stop'),
    onClose: () => told.add('close'),
  );

  Future<void> show(WidgetTester tester, GuidePane pane) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: pane)),
    ),
  );

  testWidgets('a running guide: its step, its page and what may be done', (
    tester,
  ) async {
    final run = _run();
    await show(tester, pane(run));
    expect(find.text('w-untitled'), findsOneWidget);
    expect(find.text('w-do g1'), findsOneWidget);
    expect(find.text('w-step 1/3'), findsOneWidget);
    expect(find.text('w-page /store'), findsOneWidget);
    expect(tester.widget<TextButton>(_key('back')).onPressed, isNull);
    expect(_key('done'), findsOneWidget);
    expect(_key('close'), findsNothing);

    // A command nobody can say is done; the author's title stands above.
    await show(tester, pane(_run(title: 'Ordering')..acknowledge()));
    expect(find.text('Ordering'), findsOneWidget);
    expect(find.text('w-do g2'), findsOneWidget);
    expect(_key('done'), findsNothing);
    expect(tester.widget<TextButton>(_key('back')).onPressed, isNotNull);
  });

  testWidgets('a command waits for its answer; a refusal shows the advice', (
    tester,
  ) async {
    final run = _run()..acknowledge();
    final token = run.onAction(_order);
    await show(tester, pane(run));
    expect(_key('waiting'), findsOneWidget);
    expect(_key('skip'), findsNothing);
    expect(tester.widget<TextButton>(_key('back')).onPressed, isNull);

    run.onOutcome(_refused, token: token);
    await show(tester, pane(run));
    expect(find.text('w-do g2r1'), findsOneWidget);
    expect(find.text('w-recovery'), findsOneWidget);
    expect(_key('waiting'), findsNothing);
  });

  testWidgets('why nothing is pointed at is said, one reason at a time', (
    tester,
  ) async {
    await show(tester, pane(_run(), recordClosed: true, targetTwice: true));
    expect(find.text('w-open-record /store'), findsOneWidget);
    expect(find.text('w-several'), findsNothing);
    await show(tester, pane(_run(), targetTwice: true, targetMissing: true));
    expect(find.text('w-several'), findsOneWidget);
    expect(find.text('w-not-on-screen'), findsNothing);
    await show(tester, pane(_run(), targetMissing: true));
    expect(find.text('w-not-on-screen'), findsOneWidget);
    await show(tester, pane(_run(), blocked: true, targetMissing: true));
    expect(find.text('w-blocked'), findsOneWidget);
    expect(find.text('w-not-on-screen'), findsNothing);
    expect(_key('show-me'), findsNothing);
    expect(tester.widget<ButtonStyleButton>(_key('go-to-page')).onPressed,
        isNull);
  });

  testWidgets('a paused guide says why and goes on only where it can', (
    tester,
  ) async {
    final run = _run()..pause();
    await show(tester, pane(run, pausedFor: 'nightfall'));
    expect(_key('paused-nightfall'), findsOneWidget);
    expect(find.text('w-paused'), findsOneWidget);
    expect(_key('done'), findsNothing);
    await tester.tap(_key('resume'));
    expect(told, ['resume']);

    await show(tester, pane(run, canResume: false));
    expect(_key('paused-other'), findsOneWidget);
    expect(_key('resume'), findsNothing);
  });

  testWidgets('an ended guide: gone through, with what was left out, stopped', (
    tester,
  ) async {
    final all = _run()..acknowledge();
    all.onOutcome(_ordered, token: all.onAction(_order));
    all.acknowledge();
    await show(tester, pane(all));
    expect(find.text('w-completed'), findsOneWidget);
    expect(_key('stop'), findsNothing);
    expect(_key('minimize'), findsNothing);
    await tester.tap(_key('close'));
    expect(told, ['close']);

    await show(tester, pane(_run()..acknowledge()..skip()..acknowledge()));
    expect(find.text('w-left-out 1'), findsOneWidget);

    await show(tester, pane(_run()..stop()));
    expect(find.text('w-stopped'), findsOneWidget);
    expect(_key('back'), findsNothing);
  });

  testWidgets('every button tells the host', (tester) async {
    // Back from the second step, so that every button of a step is there.
    await show(tester, pane(_run()..acknowledge()..skip()));
    expect(find.text('w-no-destination'), findsOneWidget);
    for (final name in [
      'minimize',
      'stop',
      'steps',
      'back',
      'skip',
      'show-me',
      'done',
    ]) {
      await tester.tap(_key(name));
    }
    expect(told, [
      'minimize',
      'stop',
      'steps',
      'back',
      'skip',
      'show-me',
      'done',
    ]);
    told.clear();
    await show(tester, pane(_run()));
    await tester.tap(_key('go-to-page'));
    expect(told, ['open g1']);
  });

  testWidgets('the list names every step, its page and how far it got', (
    tester,
  ) async {
    final run = _run()..acknowledge();
    await show(tester, pane(run, showSteps: true));
    final list = _key('step-list');
    Finder inList(Finder f) => find.descendant(of: list, matching: f);
    expect(inList(find.text('w-page /store')), findsNWidgets(2));
    expect(inList(find.text('w-no-destination')), findsOneWidget);
    expect(inList(find.byTooltip('w-acknowledged')), findsOneWidget);
    expect(inList(find.byTooltip('w-pending')), findsNWidgets(2));
    await tester.tap(_key('list-g3'));
    expect(told, ['open g3']);

    // While a command waits for its answer, no other step can be opened.
    run.onAction(_order);
    await show(tester, pane(run, showSteps: true));
    await tester.tap(_key('list-g3'));
    expect(told, ['open g3']);
  });

  test('the circle\'s menu offers what the pane would', () {
    List<String> ids(GuidePane pane) => [
      for (final a in guideMenuActions(pane, onUnfold: () => told.add('unfold')))
        a.id,
    ];
    final second = _run()..acknowledge();
    expect(ids(pane(_run())), [
      'open',
      'show-me',
      'go-to-page',
      'done',
      'skip',
      'stop',
    ]);
    expect(ids(pane(second)), [
      'open',
      'show-me',
      'go-to-page',
      'skip',
      'back',
      'stop',
    ]);
    expect(ids(pane(second, blocked: true)), ['open', 'skip', 'back', 'stop']);
    second.onAction(_order); // waits for its answer
    expect(ids(pane(second)), ['open', 'show-me', 'go-to-page', 'stop']);
    final paused = _run()..pause();
    expect(ids(pane(paused)), ['open', 'resume', 'stop']);
    expect(ids(pane(paused, canResume: false)), ['open', 'stop']);

    for (final a in guideMenuActions(
      pane(_run()),
      onUnfold: () => told.add('unfold'),
    )) {
      a.perform();
    }
    expect(told, ['unfold', 'open g1', 'open g1', 'done', 'skip', 'stop']);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a followed guide counts: whatever the person really did, in whichever
// order, and nothing that nobody saw.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/builtin_guides.dart';
import 'package:deskilo/features/task_recorder/guide/guide_runner.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/guide_player_app.dart';

GuideStep tap(String id, String on, {bool optional = false}) =>
    performStep(id, RecorderActions.uiTap, on, optional: optional);

void main() {
  test('a command repeated straight after a refusal counts, once', () {
    final run = GuideRun(guideOf([commandStep('g1')]));
    var token = run.onAction(RecorderActions.uiCommand, target: formCommand);
    run.onOutcome(RecorderOutcomes.commandRefused, token: token);
    expect(run.current!.id, 'g1r1');
    // The advice is not marked done: the person corrects and presses again.
    token = run.onAction(RecorderActions.uiCommand, target: formCommand);
    expect(token, isNotNull);
    run.onOutcome(RecorderOutcomes.commandDone, token: token);
    expect(run.statusOf('g1').name, 'done');
    expect(run.state, GuideRunState.completed);
  });

  test('a second refusal shows the advice again', () {
    final run = GuideRun(guideOf([commandStep('g1')]));
    for (var i = 0; i < 2; i++) {
      final token = run.onAction(
        RecorderActions.uiCommand,
        target: formCommand,
      );
      expect(run.statusOf('g1').name, 'waiting');
      run.onOutcome(RecorderOutcomes.commandRefused, token: token);
      expect(run.current!.id, 'g1r1');
    }
  });

  test('a finished step stays finished after Back and Skip', () {
    final run = GuideRun(guideOf([tap('g1', 'a'), tap('g2', 'b')]))
      ..onAction(RecorderActions.uiTap, target: 'a')
      ..back()
      ..skip();
    expect(run.statusOf('g1').name, 'done');
    expect(run.current!.id, 'g2');
  });

  test('a later step done first is noticed; the one between is passed', () {
    final run = GuideRun(
      guideOf([tap('g1', 'a', optional: true), tap('g2', 'b'), tap('g3', 'c')]),
    )..onAction(RecorderActions.uiTap, target: 'b');
    expect(run.statusOf('g2').name, 'done');
    expect(run.statusOf('g1').name, 'passed');
    expect(run.current!.id, 'g3');
  });

  test('a step beyond the next one that is not optional is not heard', () {
    final run = GuideRun(
      guideOf([tap('g1', 'a'), tap('g2', 'b'), tap('g3', 'c')]),
    )..onAction(RecorderActions.uiTap, target: 'c');
    expect(run.statusOf('g3').name, 'pending');
    expect(run.current!.id, 'g1');
  });

  test('a passed step that is done afterwards becomes done', () {
    final run = GuideRun(
      guideOf([tap('g1', 'a'), tap('g2', 'b'), tap('g3', 'c')]),
    )
      ..onAction(RecorderActions.uiTap, target: 'b')
      ..onAction(RecorderActions.uiTap, target: 'a');
    expect(run.statusOf('g1').name, 'done');
    expect(run.current!.id, 'g3');
  });

  test('a control without a name never carries the guide ahead', () {
    final run = GuideRun(
      guideOf([tap('g1', 'a'), tap('g2', uiUnkeyed)]),
    )..onAction(RecorderActions.uiTap, target: uiUnkeyed);
    expect(run.current!.id, 'g1');
    expect(run.statusOf('g1').name, 'pending');
  });

  test('a confirmed command of the guide counts, whatever the order', () {
    final run = GuideRun(
      guideOf([tap('g1', 'a'), tap('g2', 'b'), commandStep('g3')]),
    );
    final token = run.onAction(RecorderActions.uiCommand, target: formCommand);
    expect(run.current!.id, 'g1');
    run.onOutcome(RecorderOutcomes.commandDone, token: token);
    expect(run.statusOf('g3').name, 'done');
    // It is not asked for a second time.
    run
      ..onAction(RecorderActions.uiTap, target: 'a')
      ..onAction(RecorderActions.uiTap, target: 'b');
    expect(run.state, GuideRunState.completed);
  });

  test('"Book a place" goes on when today is the right day', () {
    final run = GuideRun(
      builtinGuide(AppLocalizationsEn(), BuiltinGuide.bookAPlace),
    )
      ..acknowledge()
      ..onAction(RecorderActions.openReserve)
      ..onAction(RecorderActions.selectResource);
    final token = run.onAction(RecorderActions.confirmBooking);
    expect(token, isNotNull);
    run.onOutcome(RecorderOutcomes.bookingConfirmed, token: token);
    expect(run.state, GuideRunState.completed);
  });

  testWidgets('an answer counts though the membership is still unclear', (
    tester,
  ) async {
    final c = await pumpPlayer(tester);
    final session = c.read(guideSessionProvider.notifier);
    expect(session.start(guideOf([commandStep('g1')])), isTrue);
    c.read(factsProvider.notifier).business('w', 'W', member: false);
    final token = session.action(
      RecorderActions.uiCommand,
      target: formCommand,
    );
    session.outcome(RecorderOutcomes.commandDone, token: token);
    expect(stepStatus(c, 'g1'), 'done');
    await endPlayer(tester, c);
  });

  testWidgets('the end says how many steps were left out', (tester) async {
    final c = await pumpPlayer(tester);
    c
        .read(guideSessionProvider.notifier)
        .start(
          guideOf([
            tap('g1', 'a', optional: true),
            tap('g2', 'b'),
            tap('g3', 'c'),
          ]),
        );
    await settleGuide(tester);
    // An optional step is skipped; any other is gone on without.
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('guide-host-skip')));
    await settleGuide(tester);
    expect(find.text('Go on without this'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('guide-host-skip')));
      await settleGuide(tester);
    }
    expect(find.text('Gone through, 2 steps left out.'), findsOneWidget);
    expect(find.text('Guide completed.'), findsNothing);
    await endPlayer(tester, c);
  });

  testWidgets('an optional step that was passed is not left out', (
    tester,
  ) async {
    final c = await pumpPlayer(tester);
    final session = c.read(guideSessionProvider.notifier)
      ..start(guideOf([tap('g1', 'a', optional: true), tap('g2', 'b')]));
    await settleGuide(tester);
    session.action(RecorderActions.uiTap, target: 'b');
    await settleGuide(tester);
    expect(find.text('Guide completed.'), findsOneWidget);
    await endPlayer(tester, c);
  });
}

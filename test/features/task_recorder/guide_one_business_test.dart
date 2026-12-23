// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A guide belongs to the business in which its first step on a business page
// was done: going to another one pauses it, coming back lets it go on.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_runner.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/guide_player_app.dart';

void main() {
  testWidgets('another business pauses the guide and names both; back in the '
      'first one it goes on', (tester) async {
    final c = await pumpPlayer(tester);
    final facts = c.read(factsProvider.notifier)..business('a', 'Atelier');
    final session = c.read(guideSessionProvider.notifier)
      ..start(
        guideOf([
          performStep('g1', RecorderActions.uiTap, fieldKey),
          performStep('g2', RecorderActions.uiTap, buttonKey),
        ]),
      )
      ..action(RecorderActions.uiTap, target: fieldKey);
    await settleGuide(tester);
    expect(stepStatus(c, 'g1'), 'done');

    facts.business('b', 'Bureau');
    await settleGuide(tester);
    expect(
      c.read(guideSessionProvider).run!.state,
      GuideRunState.paused,
      reason: 'the next step would happen in the wrong business',
    );
    expect(find.textContaining('Atelier'), findsOneWidget);
    expect(find.textContaining('Bureau'), findsOneWidget);
    final goOn = find.byKey(const ValueKey('guide-host-resume'));
    expect(goOn, findsNothing);
    expect(session.resume(), isFalse);

    facts.business('a', 'Atelier');
    await settleGuide(tester);
    expect(find.textContaining('Bureau'), findsNothing);
    await tester.tap(goOn);
    await settleGuide(tester);
    session.action(RecorderActions.uiTap, target: buttonKey);
    await settleGuide(tester);
    expect(c.read(guideSessionProvider).run!.state, GuideRunState.completed);
    await endPlayer(tester, c);
  });

  testWidgets('steps in Me bind the guide to no business', (tester) async {
    final c = await pumpPlayer(tester);
    final facts = c.read(factsProvider.notifier)..business('a', 'Atelier');
    final session = c.read(guideSessionProvider.notifier)
      ..start(
        guideOf([
          performStep(
            'g1',
            RecorderActions.uiTap,
            fieldKey,
            destination: '/me?tab=home',
          ),
          performStep('g2', RecorderActions.uiTap, switchKey),
          performStep('g3', RecorderActions.uiTap, buttonKey),
        ]),
      )
      ..action(RecorderActions.uiTap, target: fieldKey);
    // The business is chosen in Me: the guide goes on in the chosen one.
    facts.business('b', 'Bureau');
    await settleGuide(tester);
    expect(c.read(guideSessionProvider).run!.state, GuideRunState.running);
    session.action(RecorderActions.uiTap, target: switchKey);
    facts.business('a', 'Atelier');
    await settleGuide(tester);
    expect(c.read(guideSessionProvider).run!.state, GuideRunState.paused);
    await endPlayer(tester, c);
  });
}

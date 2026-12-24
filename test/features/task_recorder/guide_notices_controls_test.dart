// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a followed guide notices a control: by what it did, whichever way the
// person used it, and a field by what it holds when the person goes on.
import 'package:deskilo/core/observe/task_observer.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_runner.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/guide_player_app.dart';

/// Hears what the capture tells, without a guide in between.
class _Ear with TaskListener {
  final List<String> heard = [];

  @override
  bool get followsControls => true;

  @override
  void step(TaskStep step) => heard.add('${step.action} ${step.target}');
}

void _start(ProviderContainer c, List<GuideStep> steps) =>
    c.read(guideSessionProvider.notifier).start(guideOf(steps));

void main() {
  for (final way in PressWay.values) {
    testWidgets('a button used by ${way.name} completes its step, once', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final c = await pumpPlayer(tester);
      _start(c, [performStep('g1', RecorderActions.uiTap, buttonKey)]);
      await settleGuide(tester);
      await press(tester, buttonKey, way);
      expect(stepStatus(c, 'g1'), 'done');
      final ear = _Ear();
      final stopListening = taskObserver.listen(ear);
      await press(tester, buttonKey, way);
      stopListening();
      expect(
        ear.heard.where((h) => h.startsWith(RecorderActions.uiTap)),
        ['${RecorderActions.uiTap} $buttonKey'],
      );
      await endPlayer(tester, c);
      semantics.dispose();
    });
  }

  testWidgets('a switch counts by its change, without a recording', (
    tester,
  ) async {
    final c = await pumpPlayer(tester);
    _start(c, [performStep('g1', RecorderActions.uiTap, switchKey)]);
    await settleGuide(tester);
    await press(tester, switchKey, PressWay.pointer);
    expect(stepStatus(c, 'g1'), 'done');
    await endPlayer(tester, c);
  });

  testWidgets('a switch that did not change does not count', (tester) async {
    final c = await pumpPlayer(
      tester,
      form: const PlayerForm(switchWorks: false),
    );
    _start(c, [performStep('g1', RecorderActions.uiTap, switchKey)]);
    await settleGuide(tester);
    await press(tester, switchKey, PressWay.pointer);
    expect(stepStatus(c, 'g1'), 'pending');
    await endPlayer(tester, c);
  });

  testWidgets('the checkbox of a tile and a chip count by their change', (
    tester,
  ) async {
    var checked = false;
    var chosen = false;
    final c = await pumpPlayer(
      tester,
      form: StatefulBuilder(
        builder: (_, set) => Scaffold(
          body: Column(
            children: [
              CheckboxListTile(
                key: const ValueKey(switchKey),
                value: checked,
                onChanged: (v) => set(() => checked = v!),
                title: const Text('tile'),
              ),
              FilterChip(
                key: const ValueKey(buttonKey),
                selected: chosen,
                onSelected: (v) => set(() => chosen = v),
                label: const Text('chip'),
              ),
            ],
          ),
        ),
      ),
    );
    _start(c, [
      performStep('g1', RecorderActions.uiTap, switchKey),
      performStep('g2', RecorderActions.uiTap, buttonKey),
    ]);
    await settleGuide(tester);
    await press(tester, switchKey, PressWay.pointer);
    expect(stepStatus(c, 'g1'), 'done');
    await press(tester, buttonKey, PressWay.pointer);
    expect(stepStatus(c, 'g2'), 'done');
    await endPlayer(tester, c);
  });

  testWidgets('typing in the last field, then pressing, completes both', (
    tester,
  ) async {
    final c = await pumpPlayer(tester);
    _start(c, [
      performStep('g1', RecorderActions.uiCommitField, fieldKey),
      performStep('g2', RecorderActions.uiTap, buttonKey),
    ]);
    await settleGuide(tester);
    await tester.enterText(find.byKey(const ValueKey(fieldKey)), 'abc');
    await settleGuide(tester);
    expect(stepStatus(c, 'g1'), 'pending');
    await press(tester, buttonKey, PressWay.pointer);
    expect(stepStatus(c, 'g1'), 'done');
    expect(stepStatus(c, 'g2'), 'done');
    await endPlayer(tester, c);
  });

  testWidgets('a field entered and left empty does not count', (tester) async {
    final c = await pumpPlayer(tester);
    _start(c, [performStep('g1', RecorderActions.uiCommitField, fieldKey)]);
    await settleGuide(tester);
    final field = find.byKey(const ValueKey(fieldKey));
    await tester.tap(field);
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await settleGuide(tester);
    expect(stepStatus(c, 'g1'), 'pending');
    await tester.enterText(field, 'abc');
    FocusManager.instance.primaryFocus?.unfocus();
    await settleGuide(tester);
    expect(stepStatus(c, 'g1'), 'done');
    await endPlayer(tester, c);
  });

  testWidgets('pointer, keyboard and screen reader all finish the same guide, '
      'narrow and wide', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final width in const [390.0, 1440.0]) {
      for (final way in PressWay.values) {
        final c = await pumpPlayer(tester, width: width);
        _start(c, [
          performStep('g1', RecorderActions.uiCommitField, fieldKey),
          performStep('g2', RecorderActions.uiTap, switchKey),
          commandStep('g3'),
        ]);
        await settleGuide(tester);
        await tester.enterText(find.byKey(const ValueKey(fieldKey)), 'abc');
        await press(tester, switchKey, way);
        await press(tester, buttonKey, way);
        final run = c.read(guideSessionProvider).run!;
        final reason = '${way.name} at $width';
        for (final step in run.guide.steps) {
          expect(run.statusOf(step.id).name, 'done', reason: reason);
        }
        expect(run.state, GuideRunState.completed, reason: reason);
        await endPlayer(tester, c);
      }
    }
    semantics.dispose();
  });
}

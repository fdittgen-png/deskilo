// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guide state machine and the order of a recovery, used by a host that is
// not Deskilo (the inspection checklist).

import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:test/test.dart';

import '../example/inspection_checklist.dart';

TaskGuide _guide() => TaskGuide(
  actionContractVersion: 1,
  steps: [
    const GuideStep(id: 'g1', kind: GuideStepKind.instruction, text: 'Read.'),
    const GuideStep(
      id: 'g2',
      kind: GuideStepKind.perform,
      action: Inspection.check,
    ),
    const GuideStep(
      id: 'g3',
      kind: GuideStepKind.perform,
      action: Inspection.submit,
      expectedOutcomes: {Inspection.reportFiled},
      recovery: [
        GuideStep(id: 'g3r1', kind: GuideStepKind.instruction, text: 'Fix.'),
      ],
    ),
  ],
);

GuideRun _run() => GuideRun(_guide(), registry: inspectionCatalogue());

void main() {
  group('guide state machine and recovery ordering', () {
    test(
      'a command waits for its real outcome; a tap alone completes nothing',
      () {
        final run = _run()..acknowledge();
        run.onAction(Inspection.check);
        expect(run.current!.id, 'g3');
        final token = run.onAction(Inspection.submit);
        expect(run.statusOf('g3'), GuideStepStatus.waiting);
        run.onOutcome(Inspection.reportFiled, token: token);
        expect(run.state, GuideRunState.completed);
      },
    );

    test('a refusal enters the recovery, then returns to the same step', () {
      final run = _run()..acknowledge();
      run.onAction(Inspection.check);
      var token = run.onAction(Inspection.submit);
      run.onOutcome(Inspection.reportRefused, token: token);
      expect(run.current!.id, 'g3r1');
      run.acknowledge();
      expect(run.current!.id, 'g3');
      token = run.onAction(Inspection.submit);
      run.onOutcome(Inspection.reportFiled, token: token);
      expect(run.state, GuideRunState.completed);
    });

    test('a pause never assumes a waiting command happened', () {
      final run = _run()..acknowledge();
      run.onAction(Inspection.check);
      final token = run.onAction(Inspection.submit);
      run
        ..pause()
        ..resume();
      expect(run.statusOf('g3'), GuideStepStatus.pending);
      expect(run.uncertain, isTrue);
      run.onOutcome(Inspection.reportFiled, token: token);
      expect(run.state, GuideRunState.running, reason: 'an old answer');
    });

    test(
      'abandonAttempt: the late answer of another scope completes nothing',
      () {
        final run = _run()..acknowledge();
        run.onAction(Inspection.check);
        expect(run.wouldAttemptCommand(Inspection.submit), isTrue);
        final token = run.onAction(Inspection.submit);
        run.abandonAttempt();
        run.onOutcome(Inspection.reportFiled, token: token);
        expect(run.statusOf('g3'), GuideStepStatus.pending);
        expect(run.uncertain, isTrue);
      },
    );
  });
}

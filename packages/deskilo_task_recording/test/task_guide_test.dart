// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guide's model on its own: what a step knows about its place in the
// guide, without anybody reading it out of the step's id.

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:test/test.dart';

/// A guide of one command with one piece of advice. The ids say nothing
/// about which is which.
TaskGuide _guide() => TaskGuide(
  actionContractVersion: 1,
  steps: const [
    GuideStep(
      id: 'order',
      kind: GuideStepKind.perform,
      action: 'item.save',
      expectedOutcomes: {'saved'},
      recovery: [
        GuideStep(id: 'look', kind: GuideStepKind.instruction, text: 'Look.'),
      ],
    ),
    GuideStep(id: 'after', kind: GuideStepKind.instruction),
  ],
);

void main() {
  test('a guide tells the steps of a recovery that they are advice', () {
    final guide = _guide();
    expect(guide.steps.map((s) => s.isAdvice), [false, false]);
    expect(guide.steps.first.recovery.single.isAdvice, isTrue);
  });

  test('a changed copy of a step is still advice', () {
    final advice = _guide().steps.first.recovery.single;
    final copy = advice.copyWith(text: 'Look again.', optional: true);
    expect(copy.isAdvice, isTrue);
    expect(copy.text, 'Look again.');
    expect(copy.optional, isTrue);
  });

  test('a step taken out of a recovery into the guide is no advice', () {
    final guide = _guide();
    final moved = TaskGuide(
      actionContractVersion: 1,
      steps: [guide.steps.first.recovery.single],
    );
    expect(moved.steps.single.isAdvice, isFalse);
  });
}

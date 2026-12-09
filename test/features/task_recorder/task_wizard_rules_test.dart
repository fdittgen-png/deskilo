// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the task wizard's rules, apart from the screen: which task files hold a guide.
import 'dart:convert';

import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_codec.dart';
import 'package:deskilo/features/task_recorder/presentation/screens/task_wizard/task_wizard_rules.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final guide = TaskGuide(actionContractVersion: actionContractVersion, steps: const [
    GuideStep(id: 'g1', kind: GuideStepKind.instruction, destination: '/reserve'),
  ]);

  test('a guide file reads back as its guide', () {
    final read = guideInTaskFile(utf8.encode(encodeGuideText(guide)));
    expect(read?.steps.map((s) => s.id), ['g1']);
  });

  test('a file that is not a guide is not one, whatever it holds', () {
    expect(guideInTaskFile(utf8.encode('{"format": "deskilo.task-recording"}')), isNull);
    expect(guideInTaskFile(const [0xff, 0xfe, 0x00]), isNull, reason: 'not UTF-8');
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the named step ids are the catalogue's, and no other.

import 'package:deskilo/features/workspace/domain/setup_step_id.dart';
import 'package:deskilo/features/workspace/domain/setup_steps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every catalogue step has a named id, and no named id lacks a step', () {
    expect(
      {
        for (final s in SetupStepId.values)
          if (s != SetupStepId.unknown) s.wire,
      },
      {for (final s in setupSteps) s.id},
    );
  });

  test('a step this app does not know reads as unknown', () {
    expect(SetupStepId.fromWire('loyalty_future'), SetupStepId.unknown);
    expect(SetupStepId.fromWire(''), SetupStepId.unknown);
    expect(SetupStepId.fromWire('member_rights'), SetupStepId.memberRights);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the validator scopes are the policy's wire, and a scope this
// build does not know stays unknown (the editor then keeps it as it was).

import 'package:deskilo/features/events/domain/validator_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each scope reads back from its wire', () {
    for (final s in ValidatorScope.values) {
      if (s == ValidatorScope.unknown) continue;
      expect(ValidatorScope.fromWire(s.wire), s);
    }
    expect(
      [for (final s in ValidatorScope.values) s.wire],
      ['admins', 'listed', 'members', ''],
    );
  });

  test('a scope this build does not know reads as unknown', () {
    expect(ValidatorScope.fromWire('teams'), ValidatorScope.unknown);
    expect(ValidatorScope.fromWire(null), ValidatorScope.unknown);
    expect(ValidatorScope.fromWire(''), ValidatorScope.unknown);
  });
}

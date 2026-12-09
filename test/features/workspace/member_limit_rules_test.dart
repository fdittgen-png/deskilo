// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's booking caps, apart from their dialogs: a custom count is
// a whole number from 1 to 100, and the reset pick clears the cap.
import 'package:deskilo/features/workspace/presentation/member_admin/member_limit_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a custom cap is a whole number from 1 to 100', () {
    expect(customLimitOf(' 7 '), 7);
    expect(customLimitOf('1'), 1);
    expect(customLimitOf('100'), 100);
    expect(customLimitOf('0'), isNull);
    expect(customLimitOf('101'), isNull);
    expect(customLimitOf('two'), isNull);
    expect(customLimitOf(''), isNull);
  });

  test('the reset pick clears the cap; any other pick is the count', () {
    expect(limitOfPick(limitReset), isNull);
    expect(limitOfPick(3), 3);
  });

  test('every preset is a cap the custom field would accept', () {
    for (final p in [...reservationLimitPresets, ...simultaneousLimitPresets]) {
      expect(customLimitOf('$p'), p);
    }
  });
}

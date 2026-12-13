// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4938 point 2 -- a currency's total keeps a figure the server did not give unknown, never 0.
import 'package:deskilo/features/workspace/domain/organisation_overview.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a figure the server gave is read; one it did not give is unknown, not 0',
    () {
      final t = OverviewTotal.fromJson({
        'currency': 'EUR',
        'houses': 2,
        'invoiced': {'minor': 125000},
        'collected': {'minor': 0},
        'incomplete': true,
      });
      expect(t.invoiced, 125000);
      expect(t.collected, 0, reason: 'a real zero stays a zero');
      expect(t.overdue, isNull, reason: 'no figure is unknown');
      expect(t.incomplete, isTrue);
    },
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4571 -- a series' "until" picker reaches as far as the workspace's `max_series_days`, the bound
// `create_series` refuses past (0079); a workspace that stores none, or rules that cannot be read,
// keep the server's own default of 180 days, so the picker never offers an end the server refuses.
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet_parts.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('max_series_days', () {
    test('a stored value is read', () {
      expect(BookingPolicies.fromRules({'max_series_days': 60}).maxSeriesDays, 60);
      expect(BookingPolicies.fromRules({'max_series_days': '45'}).maxSeriesDays, 45);
    });

    test('an absent or unreadable value is the server default, never zero', () {
      expect(BookingPolicies.fromRules(null).maxSeriesDays, BookingPolicies.defaultMaxSeriesDays);
      expect(BookingPolicies.fromRules({'max_series_days': 'soon'}).maxSeriesDays, 180);
      expect(BookingPolicies.fromRules({'max_series_days': 0}).maxSeriesDays, 1);
    });

    test('a copy for another field keeps the stored value', () {
      final copied = BookingPolicies.fromRules({'max_series_days': 90}).copyWith(adminCheckOut: true);
      expect(copied.maxSeriesDays, 90);
      expect(copied.adminCheckOut, isTrue);
    });
  });

  Future<DatePickerDialog> openPicker(WidgetTester tester, int lastDays) async {
    final first = DateTime.utc(2026, 12, 1, 9);
    await pumpApp(
      tester,
      Scaffold(
        body: BookingDateTile(label: 'Until', value: first, first: first, lastDays: lastDays, onPicked: (_) {}),
      ),
    );
    await tester.tap(find.text('Until'));
    await tester.pumpAndSettle();
    return tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
  }

  // Calendar days, not hours: across a clock change one of the days is 23 hours long.
  int days(DatePickerDialog d) => DateTime.utc(d.lastDate.year, d.lastDate.month, d.lastDate.day)
      .difference(DateTime.utc(d.firstDate.year, d.firstDate.month, d.firstDate.day))
      .inDays;

  testWidgets('the until picker ends on the last day the workspace accepts', (tester) async {
    expect(days(await openPicker(tester, 30)), 30);
  });

  testWidgets('with the server default the picker reaches 180 days, across a clock change', (tester) async {
    expect(days(await openPicker(tester, BookingPolicies.defaultMaxSeriesDays)), 180);
  });
}

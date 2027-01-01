// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4051 -- the Demo business's invoices fall due as its default payment-term profile says: the server sets an issued
// invoice's due date from that profile (invoice_maturity_freeze), so a seeded invoice due on another day would show
// a participant one term on the profiles page and another on the invoice.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/features/money/data/in_memory_payment_term_profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every bill of a month in the home business falls due its default profile\'s days after it was issued', () async {
    final profiles = await InMemoryPaymentTermProfiles.starter(demoFirstSpaceId, netTen: true).profiles(demoFirstSpaceId);
    final days = profiles.singleWhere((p) => p.isDefault).dueDays;
    expect(days, 10, reason: 'the Demo business bills its members monthly at ten days');
    final fixture = DemoFixture.build();
    // the bills of the members, by month; a customer's order, a room hired out and a credit note have terms of their own
    final due = [
      for (final i in fixture.money.invoices)
        if (i.workspaceId == demoFirstSpaceId && i.dueOn != null && (i.period?.isNotEmpty ?? false)) i,
    ];
    expect(due.length, greaterThan(5), reason: 'the year of invoices is checked, not an empty list');
    final wrong = [
      for (final i in due)
        if (i.dueOn != addCalendarDays(DateTime(i.issuedAt.year, i.issuedAt.month, i.issuedAt.day), days))
          '${i.number}: issued ${i.issuedAt}, due ${i.dueOn}',
    ];
    expect(wrong, isEmpty);
  });
}

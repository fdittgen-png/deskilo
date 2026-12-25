// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Nothing to pay" says which list it is about where invoices billed to the person as a customer stand open below it.
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/my_finances_screen.dart' show show;

const _all = 'Nothing to pay — you are up to date.';
const _member = 'Nothing to pay as a member.';

/// An invoice of a business the person is no member of, in [state].
FinanceInvoice _billed(FinanceState state) => FinanceInvoice(
  timezone: 'Europe/Paris',
  id: 'b-1',
  workspaceId: 'w-9',
  workspaceName: 'Print House',
  number: 'P-1',
  issuedAt: DateTime.utc(2026, 9),
  totalCents: 5000,
  paidCents: 0,
  currency: 'EUR',
  state: state,
  billingOnly: true,
  financialSubjectId: 'subject-1',
);

void main() {
  testWidgets('with an open invoice as a customer, it speaks of what is owed as a member', (tester) async {
    await show(tester, FinanceOverview(billed: [_billed(FinanceState.open)]));
    expect(find.text(_member), findsOneWidget);
    expect(find.text(_all), findsNothing);
    expect(find.byKey(const ValueKey('billed-section')), findsOneWidget);
  });

  testWidgets('with nothing open anywhere it says the person is up to date', (tester) async {
    await show(tester, FinanceOverview(billed: [_billed(FinanceState.paid)]));
    expect(find.text(_all), findsOneWidget);
    expect(find.text(_member), findsNothing);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer is written in the list as on the invoice: the company, else the first name and the LAST NAME in capitals.
// The order of the list and what its search finds follow the name as it was typed.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A customer [first] [last], of [company] when given.
BillingParty _party(String id, String first, String last, {String company = ''}) => BillingParty(
  subjectId: id,
  revision: 1,
  draft: BillingPartyDraft(firstName: first, lastName: last, company: company, countryCode: 'DE'),
);

void main() {
  final anna = _party('c-1', 'Anna', 'Weiß');
  final ben = _party('c-2', 'anna', 'weisz');
  final lumi = _party('c-3', 'Colette', 'Marchand', company: 'Atelier Lumi');

  test('a customer is named as the invoice names them', () {
    for (final p in [anna, ben, lumi]) {
      final d = p.draft;
      expect(p.displayName, PersonalInfo(firstName: d.firstName, lastName: d.lastName, company: d.company).fullName);
    }
    expect(_party('c-4', 'Hugo', 'Perrault').displayName, 'Hugo PERRAULT');
    expect(lumi.displayName, 'Atelier Lumi');
  });

  testWidgets('the list shows the invoice name, in the order and with the hits of the typed one', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    final repo = FakeBillingCustomerRepository();
    for (final p in [anna, ben, lumi]) {
      repo.seed(workspace.workspaces.first.id, p);
    }
    await pumpApp(
      tester,
      const BillingCustomersScreen(),
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        billingCustomerRepositoryProvider.overrideWithValue(repo),
      ],
      size: const Size(1200, 900),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('records-sort-name')));
    await tester.pumpAndSettle();
    // capitals or none, "Weiß" stands before "weisz", as its two s are read
    final shown = find.text(anna.displayName), other = find.text(ben.displayName);
    expect(tester.getTopLeft(shown).dy, lessThan(tester.getTopLeft(other).dy));
    expect(tester.getTopLeft(find.text('Atelier Lumi')).dy, greaterThan(0));

    await tester.enterText(find.byKey(const ValueKey('billing-customers-search')), 'anna weiß');
    await tester.pumpAndSettle();
    expect(shown, findsOneWidget);
    expect(other, findsNothing);
  });
}

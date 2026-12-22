// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first invoice of a new French business, as its owner lives it: the form says what is missing, the short sheet
// asks it on the spot, and the same form then issues.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart';

void main() {
  testWidgets('the missing address and the answer about VAT are given in the sheet, and the same form issues', (
    tester,
  ) async {
    final money = DemoMoney()..invoiceMissing = ['seller_address', 'seller_regime_unconfirmed'];
    money.ledger.add(
      LedgerEntry(
        id: 'ledger-1',
        memberId: 'member-1',
        kind: LedgerKind.charge,
        category: LedgerCategory.service,
        amountCents: 450,
        description: 'Coffee x3',
        period: currentTestPeriod(),
        createdAt: kTestNow,
      ),
    );
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR');
    await pumpInvoices(tester, money: money, workspace: workspace);

    Finder key(String name) => find.byKey(ValueKey(name));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(key('invoicing-new'));
    await tap(key('invoice-member-dropdown'));
    await tap(find.text('Flo').last);
    await tap(key('invoice-period-next'));
    final banner = key('invoice-missing-essentials');
    await tap(find.descendant(of: banner, matching: key('inline-banner-action')));
    await tester.enterText(key('legal-identity-street'), '4 rue des Lilas');
    await tester.enterText(key('legal-identity-postal-code'), '34120');
    await tester.enterText(key('legal-identity-city'), 'Pézenas');
    await tap(key('seller-facts-regime-exempt'));
    await tester.enterText(key('seller-facts-legal-id'), '812345678');
    money.invoiceMissing = const [];
    await tap(key('seller-facts-save'));

    final saved = workspace.workspaces.first;
    expect((saved.city, saved.vatRegime, saved.legalId), ('Pézenas', 'exempt', '812345678'));
    expect(banner, findsNothing, reason: 'the form read again what the invoice lacks');
    await tap(key('invoice-submit'));
    expect(money.invoices, hasLength(1));
  });
}

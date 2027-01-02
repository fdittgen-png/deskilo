// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever confirms a payment on the page of its invoice reads there that the invoice stays open and why, and finds the
// payment named on the page afterwards.
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_payment_journeys.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('a payment confirmed on the page of an invoice it does not pay says so there', (tester) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = DemoFixture.build();
    final money = f.money;
    final at = money.invoices.indexWhere((i) => i.id == 'demo-invoice-bruno');
    f.becomePersona(DemoPersona.member);
    await money.accountCommands.declareInvoicesPaid(
      workspaceId: 'ws-1',
      memberId: bruno,
      claim: InvoiceClaim(
        period: brunoPeriod(f),
        amountCents: demoStillDue(money, money.invoices[at]),
        invoiceIds: const ['demo-invoice-bruno'],
      ),
    );
    f.becomePersona(DemoPersona.owner);
    money.invoices[at] = money.invoices[at].copyWith(currency: 'USD');
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await pumpApp(tester, const InvoicePage(invoiceId: 'demo-invoice-bruno'), overrides: demoOverrides(f));
    await settle();
    await tester.tap(find.byKey(const ValueKey('invoice-page-confirm')));
    await settle();
    final words = 'Invoice ${money.invoices[at].number} is still open: the payment is in another currency.';
    expect(find.textContaining('Payment confirmed.\n$words'), findsOneWidget, reason: 'said at once');
    expect(find.text(words), findsOneWidget, reason: 'and the page names the payment');
  });
}

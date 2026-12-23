// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of invoicing while the app is being filmed: each is opened in the whole app over one business with one named
// customer, and shows the invented name of that customer and no word of the true one.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/assign_payment_sheet.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_customer_actions.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_live_pages.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/invoicing/payments_to_match_screen.dart';
import 'package:deskilo/features/money/presentation/screens/invoices_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/register_payment_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';
import 'support/filmed_documents.dart';

/// The payment of the customer that no invoice has taken yet.
late String _payment;

/// The books of [filmedBooks] with an invoice long due, a payment nobody assigned and a prepared VAT return.
Future<DemoMoney> _books() async {
  final money = await filmedBooks();
  money.invoices[0] = money.invoices[0].copyWith(
    // the month of the work decides which return it belongs to
    period: '2026-02',
    issuedAt: DateTime(2026, 2, 10),
    dueOn: DateTime(2026, 3, 10),
    lines: const [InvoiceLine(label: 'Desk', amountCents: 11900, vatPercent: 19)],
    totalCents: 11900,
  );
  money.dunningRules = const DunningRules();
  _payment = money.seedPayment('member-1', 100);
  await money.taxReporting.saveVatDeclaration(
    workspaceId: 'ws-1',
    periodStart: DateTime(2026),
    periodEnd: DateTime(2026, 3, 31),
  );
  return money;
}

/// How a page is reached: its address, or what a person opens over the invoice list and where that stands, so that the
/// list below does not answer for it; then the control, if any, that brings the customer into sight.
typedef _Way = ({
  String? path,
  ({Future<void> Function(BuildContext context, WidgetRef ref) run, Finder at})? open,
  String? then,
});

/// The window a task opens in.
final _window = find.byKey(const ValueKey('task-dialog'));

/// The pages by name.
final _pages = <String, _Way>{
  'the invoice list': (path: '/invoices', open: null, then: null),
  'the customer page': (path: '/invoices/customer/member-1', open: null, then: null),
  'the invoice page': (path: '/invoices/inv-1', open: null, then: null),
  'the invoice register': (path: '/invoice-register', open: null, then: null),
  'payments to match': (
    path: null,
    open: (
      run: (context, ref) => CustomerActions(context, ref).paymentsToMatch('member-1'),
      at: find.byType(PaymentsToMatchScreen),
    ),
    then: null,
  ),
  'assign a payment': (
    path: null,
    open: (
      run: (context, ref) => showAssignPayment(
        context,
        paymentId: _payment,
        customerId: 'member-1',
        // the name the customer page hands over
        customerName: ref.read(invoicingReceivablesProvider)!.first.customerName,
        currency: 'EUR',
      ),
      at: _window,
    ),
    then: null,
  ),
  'register a payment': (
    path: null,
    open: (run: showRegisterPaymentSheet, at: find.byKey(const ValueKey('register-payment-member-member-1'))),
    then: 'register-payment-member',
  ),
  'the reminder queue': (
    path: null,
    open: (
      run: (context, ref) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => LiveReminderQueue(onMatch: (_) {})),
      ),
      at: find.byType(LiveReminderQueue),
    ),
    then: null,
  ),
  'the repartition wizard': (path: '/money/repartition-wizard', open: null, then: null),
  'the VAT return': (path: '/vat-declarations/decl-1', open: null, then: 'vat-return-box-Kz 81'),
};

void main() {
  for (final MapEntry(key: name, value: way) in _pages.entries) {
    testWidgets('$name shows the invented customer and no word of the true one', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1440, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(
              money: await _books(),
              workspace: filmedBusiness({for (final f in WorkspaceFeature.values) f.dbKey}, 'DE'),
            ),
            testReadyWorkspaceContext(),
            recordingPrivacyProvider.overrideWithValue(true),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      app.read(routerProvider).go(way.path ?? '/invoices');
      await tester.pumpAndSettle();
      if (way.open case final open?) {
        // the element of a page that reads is the context and the reader at once
        final page = tester.element(find.byType(InvoicesScreen));
        open.run(page, page as WidgetRef).ignore();
        await tester.pumpAndSettle();
      }
      if (way.then case final key?) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }
      final at = way.open?.at ?? find.byType(DeskiloApp);
      Finder shown(String text) =>
          find.descendant(of: at, matching: find.textContaining(text, findRichText: true));
      expect(shown(inventedColette), findsWidgets);
      for (final word in colette.split(' ')) {
        expect(find.textContaining(word, findRichText: true), findsNothing, reason: word);
      }
    });
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days of a supplier's bill stand apart: the day the bank paid it is a fact, the date on the bill is stated by a person, and
// a bill without a date has the day it came in. The month a bill is for names its year when it is not the current one.
import 'dart:async';

import 'package:deskilo/features/money/domain/bank/bank_expected.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import 'purchase_bill_form_kit.dart';
import 'purchase_tax_kit.dart';

/// The debit of 3 December that paid a bill of the one supplier, [expected] being the periods it is for.
BankBillProposal _debit({List<ExpectedOccurrence> expected = const []}) => BankBillProposal(
  lineId: 'bank-1',
  grossCents: 12000,
  day: DateTime(2026, 12, 3),
  description: 'NUMA 4711',
  counterpartyName: 'Agence Numa',
  expected: expected,
);

/// The telephone's period due on [day].
ExpectedOccurrence _period(DateTime day) => ExpectedOccurrence.chosen(
  id: 'o-1',
  dueOn: day,
  amountCents: 12000,
  supplierId: 's-1',
  supplier: 'Agence Numa',
  label: 'Telephone',
);

/// Opens the form of a bill recorded from [debit].
Future<void> _open(WidgetTester tester, BillPurchases purchases, BankBillProposal debit, {Size size = const Size(1440, 900)}) => openNewBill(
  tester,
  purchases: purchases,
  size: size,
  open: (context) => unawaited(showPurchaseBillDialog(context, 'ws', proposal: debit)),
);

/// The text typed in the date field [key].
String _day(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: billField(key), matching: find.byType(EditableText))).controller.text;

void main() {
  testWidgets('the day the bank paid is said, and it is not the date of the bill', (tester) async {
    final purchases = BillPurchases();
    await _open(tester, purchases, _debit());
    expect(find.descendant(of: billField('purchase-bill-bank-day'), matching: find.textContaining('Paid on'), matchRoot: true), findsOneWidget);
    expect(_day(tester, 'purchase-invoice-date'), isEmpty);
    expect(_day(tester, 'purchase-due-date'), isEmpty, reason: 'the due day follows the date of the bill only');
    expect(billField('purchase-bill-undated'), findsOneWidget);
    expect(_day(tester, 'purchase-received-date'), '12/23/2026');
    await tapBill(tester, 'purchase-save');
    final sent = purchases.sent.single;
    expect((sent.originalDate, sent.dueOn, sent.receivedOn), (null, null, DateTime(2026, 12, 23)));
    expect(sent.toPayload()['received_on'], '2026-12-23');
    // the draft stands among the bills with the day it came in
    expect((await purchases.fetchPurchases('ws')).single.dated, DateTime(2026, 12, 23));
  });

  testWidgets('one press states that the bill has the day of the debit, and the due day follows', (tester) async {
    final purchases = BillPurchases();
    await _open(tester, purchases, _debit());
    await tapBill(tester, 'purchase-bill-same-date');
    expect(_day(tester, 'purchase-invoice-date'), '12/3/2026');
    for (final key in ['purchase-bill-same-date', 'purchase-bill-undated', 'purchase-received-date']) {
      expect(billField(key), findsNothing, reason: key);
    }
    expect(billField('purchase-bill-bank-day'), findsOneWidget);
    await tapBill(tester, 'purchase-save');
    final sent = purchases.sent.single;
    expect((sent.originalDate, sent.dueOn, sent.receivedOn), (DateTime(2026, 12, 3), DateTime(2027, 1, 2), null));
  });

  testWidgets('a bill that is sent on with its save needs the date, and nothing is written before', (tester) async {
    final purchases = BillPurchases();
    await _open(tester, purchases, _debit(expected: [_period(DateTime(2026, 12))]));
    expect(billField('purchase-bill-undated'), findsNothing, reason: 'it does not stay a draft');
    await tapBill(tester, 'purchase-save');
    expect(purchases.sent, isEmpty);
    expect(find.descendant(of: billField('purchase-invoice-date'), matching: find.text('Enter a date.')), findsOneWidget);
    await tapBill(tester, 'purchase-bill-same-date');
    await tapBill(tester, 'purchase-save');
    expect(purchases.sent.single.originalDate, DateTime(2026, 12, 3));
  });

  testWidgets('a bill typed by hand starts at today; without its date it asks the day it came in', (tester) async {
    final purchases = BillPurchases();
    await openNewBill(tester, purchases: purchases);
    await typeBill(tester, 'purchase-gross', '120.00');
    expect(_day(tester, 'purchase-invoice-date'), '12/23/2026');
    for (final key in ['purchase-bill-bank-day', 'purchase-bill-same-date', 'purchase-received-date']) {
      expect(billField(key), findsNothing, reason: key);
    }
    await dateBill(tester, 'purchase-invoice-date', '');
    await dateBill(tester, 'purchase-received-date', '12/21/2026');
    await tapBill(tester, 'purchase-save');
    expect((purchases.sent.single.originalDate, purchases.sent.single.receivedOn), (null, DateTime(2026, 12, 21)));
  });

  testWidgets('a draft opened again shows the day it came in and keeps it once it is dated', (tester) async {
    final purchases = BillPurchases();
    await pumpBill(tester, const SizedBox(), purchases: purchases);
    final draft = PurchaseBillDraft.withLines(
      lines: const [PurchaseLineDraft(grossCents: 12000, taxCents: 0)],
      purchaseId: 'p-1',
      expectedRevision: 1,
      supplierId: 's-1',
      receivedOn: DateTime(2026, 12, 20),
    );
    await openNewBill(
      tester,
      purchases: purchases,
      open: (context) => unawaited(showPurchaseBillDialog(context, 'ws', saved: (draft: draft, orderId: null))),
    );
    expect(_day(tester, 'purchase-received-date'), '12/20/2026');
    await dateBill(tester, 'purchase-invoice-date', '12/18/2026');
    expect(_day(tester, 'purchase-received-date'), '12/20/2026');
  });

  for (final (day, said) in [
    (DateTime(2026, 9, 24), 'Telephone of September,'),
    (DateTime(2025, 9, 24), 'Telephone of September 2025,'),
  ]) {
    testWidgets('the month a bill is for is said as "$said"', (tester) async {
      await _open(tester, BillPurchases(), _debit(expected: [_period(day)]));
      expect(find.descendant(of: billField('purchase-bill-period'), matching: find.textContaining(said)), findsOneWidget);
    });
  }

  testWidgets('the days fit a phone with large text', (tester) async {
    final purchases = BillPurchases();
    await _open(tester, purchases, _debit(), size: const Size(390, 844));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await tapBill(tester, 'purchase-bill-same-date');
    expect(tester.takeException(), isNull);
    expect(_day(tester, 'purchase-invoice-date'), '12/3/2026');
  });

  testWidgets('in the table a bill without a date stands at the day it came in', (tester) async {
    final purchases = purchasesWithoutDocument();
    for (final (id, dated, received) in [
      ('MAY', DateTime(2026, 5, 4), DateTime(2026, 5, 20)),
      ('OPEN', null, DateTime(2026, 5, 10)),
      ('JUNE', DateTime(2026, 6), DateTime(2026, 6, 2)),
    ]) {
      await purchases.saveDraft(
        'ws-1',
        'r-$id',
        PurchaseBillDraft.withLines(
          lines: const [PurchaseLineDraft(grossCents: 12000, taxCents: 0)],
          supplierId: 's-1',
          reference: id,
          originalDate: dated,
          receivedOn: received,
        ),
      );
    }
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: PurchasesDesk(workspaceId: 'ws-1', held: {}, doors: [])))],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: const Size(1440, 900),
      locale: const Locale('en'),
      overrides: replacingOverrides(standardTestOverrides(), [
        ...purchaseTaxOverrides(purchases, purchases.taxes),
        payablesProvider.overrideWith((ref, ws) async => const []),
        suppliersProvider.overrideWith((ref, ws) async => const []),
      ]),
    );
    await tester.pumpAndSettle();
    final ids = {for (final p in await purchases.fetchPurchases('ws-1')) p.reference: p.id};
    double top(String reference) => tester.getTopLeft(find.byKey(ValueKey('records-row-${ids[reference]}'))).dy;
    expect(top('JUNE') < top('OPEN') && top('OPEN') < top('MAY'), isTrue, reason: 'newest first, the undated one at the day it came in');
  });
}

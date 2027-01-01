// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Recording a supplier's credit note: what the form starts with, what it says the bill owes afterwards, what it refuses, and
// that a lost answer never records a second note.
import 'dart:async';

import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_note_form.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_note_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

/// The text of the widget with the key [key].
String textOf(WidgetTester tester, String key) => tester.widget<Text>(billField(key)).data!;

/// Opens the form over [purchases] in a window of [size], for the bill [billId] where one is given.
Future<void> openNote(WidgetTester tester, NotePurchases purchases, {String? billId, Size size = const Size(1440, 900)}) => openNewBill(
  tester,
  purchases: purchases,
  orders: noteOrders(),
  size: size,
  open: (context) => unawaited(showSupplierCreditNoteForm(context, 'ws', billId: billId)),
);

void main() {
  testWidgets('what is owed afterwards is one sentence: by the bill up to its last cent, beyond it by the supplier', (tester) async {
    late String Function(int owed, int note) says;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) {
            final money = appFormatOf(context).moneyIn('EUR');
            says = (owed, note) => creditNoteOutcomeText(context.l10n, money, owedCents: owed, noteCents: note);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(says(79343, 9759), 'The bill then owes €695.84');
    expect(says(9759, 9759), 'The bill then owes €0.00');
    expect(says(5000, 9759), 'The supplier then owes you €47.59');
    expect(says(0, 9759), 'The supplier then owes you €97.59');
  });

  for (final (size, line) in [(const Size(390, 844), 'credit-note-card-0'), (const Size(768, 1024), 'credit-note-row-0'), (const Size(1440, 900), 'credit-note-row-0')]) {
    testWidgets('the five rejected bags are filled in from the held bill, at ${size.width.round()} px', (tester) async {
      final purchases = NotePurchases([noteBill('bill-1')]);
      await openNote(tester, purchases, billId: 'bill-1', size: size);

      expect(billField(line), findsOneWidget);
      expect(textOf(tester, 'credit-note-total'), contains('97.59'));
      expect(textOf(tester, 'credit-note-outcome'), 'The bill then owes €695.84');
      await typeBill(tester, 'credit-note-number', 'AV-77');
      await tapBill(tester, 'credit-note-save');

      final note = purchases.notes.single;
      expect((note.billId, note.reference, note.originalDate), ('bill-1', 'AV-77', DateTime(2026, 12, 23)));
      final sent = note.lines.single; // the delivery stays at nothing and is not sent
      expect((sent.description, sent.quantity, sent.grossCents), ('Coffee beans', 5, 9759));
      expect(billField('credit-note-save'), findsNothing);
    });
  }

  testWidgets('without a bill the supplier and then its bill are chosen, the paid ones under their own heading', (tester) async {
    final purchases = NotePurchases([noteBill('paid', left: 0, state: ObligationState.open), noteBill('bill-1')]);
    await openNote(tester, purchases);
    await pickBill(tester, 'credit-note-supplier', 'Agence Numa');
    await tester.pumpAndSettle();

    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(billField('credit-note-bill-bill-1')), lessThan(top(find.text('Paid bills'))));
    expect(top(find.text('Paid bills')), lessThan(top(billField('credit-note-bill-paid'))));

    await tapBill(tester, 'credit-note-bill-paid');
    await typeBill(tester, 'credit-note-take-0', '5');
    expect(textOf(tester, 'credit-note-outcome'), 'The supplier then owes you €97.59');
  });

  testWidgets('a missing number, too many bags and a note over nothing are refused in words', (tester) async {
    final purchases = NotePurchases([noteBill('bill-1')]);
    await openNote(tester, purchases, billId: 'bill-1');
    await typeBill(tester, 'credit-note-take-0', '41');
    expect(find.textContaining('At most 40'), findsOneWidget);
    await tapBill(tester, 'credit-note-save');
    expect(find.text('Enter the number printed on the credit note'), findsOneWidget);

    await typeBill(tester, 'credit-note-number', 'AV-77');
    await typeBill(tester, 'credit-note-take-0', '0');
    await tapBill(tester, 'credit-note-save');
    expect(billField('credit-note-nothing'), findsOneWidget);
    expect(purchases.requestIds, isEmpty);

    // the delivery has no quantity: its amount is typed
    await typeBill(tester, 'credit-note-take-1', '10');
    await tapBill(tester, 'credit-note-save');
    expect(purchases.notes.single.lines.single.grossCents, 1000);
  });

  testWidgets('a date before the bill is said and allowed', (tester) async {
    final purchases = NotePurchases([noteBill('bill-1')]);
    await openNote(tester, purchases, billId: 'bill-1');
    expect(billField('credit-note-date-before'), findsNothing);
    await dateBill(tester, 'credit-note-date', '12/09/2026');
    expect(billField('credit-note-date-before'), findsOneWidget);
  });

  testWidgets('a save that got no answer keeps the entries and is sent again as the same note', (tester) async {
    final purchases = NotePurchases([noteBill('bill-1')])..refuseSave = Exception('no answer');
    await openNote(tester, purchases, billId: 'bill-1');
    await typeBill(tester, 'credit-note-number', 'AV-77');
    await tapBill(tester, 'credit-note-save');
    expect(purchases.notes, isEmpty);
    expect(textOf(tester, 'credit-note-total'), contains('97.59'));

    await tapBill(tester, 'credit-note-save');
    expect(purchases.notes, hasLength(1));
    expect(purchases.requestIds.toSet(), hasLength(1));
  });

  group('a credit for the price of goods that stay', () {
    /// Five books at 13.00 plus 5.5 %, and the way they were packed.
    const books = PurchaseLine(
      lineNo: 1, description: 'Book', grossCents: 6858, netCents: 6500, taxCents: 358, taxRatePercent: 5.5, recognitionKind: 'stock',
      serviceId: 'book', quantity: 5, unit: 'piece');
    NotePurchases bill({List<BillCreditNote> notes = const []}) => NotePurchases([noteBill('bill-9', lines: const [books, noteDelivery], notes: notes)]);

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('the amount before VAT is typed, no quantity is sent, at ${size.width.round()} px', (tester) async {
        final purchases = bill();
        await openNote(tester, purchases, billId: 'bill-9', size: size);
        // goods that go back stay the first choice, and a line without a quantity has none
        expect(billField('credit-note-take-0'), findsOneWidget);
        expect(billField('credit-note-for-price-1'), findsNothing);

        await tapBill(tester, 'credit-note-for-price-0');
        expect(billField('credit-note-take-0'), findsNothing);
        expect(find.text('Amount before VAT'), findsOneWidget);
        expect(find.text('No goods go back'), findsOneWidget);
        await typeBill(tester, 'credit-note-price-0', '5.00');
        expect(textOf(tester, 'credit-note-cents-0'), '€5.28');
        expect(textOf(tester, 'credit-note-total'), contains('5.28'));

        await typeBill(tester, 'credit-note-number', 'AV-5');
        await tapBill(tester, 'credit-note-save');
        final sent = purchases.notes.single.toPayload()['lines']! as List;
        expect(sent, [
          {
            'description': 'Book', 'gross_cents': 528, 'net_cents': 500, 'tax_cents': 28, 'tax_rate_percent': 5.5,
            'recognition_kind': 'stock', 'service_id': 'book', 'unit': 'piece', 'price_only': true,
          },
        ]);
      });
    }

    testWidgets('more than is left of the line before VAT is refused in words, and the first choice keeps what was typed', (tester) async {
      final purchases = bill(notes: const [
        BillCreditNote(id: 'n', reference: 'N', grossCents: 528, applied: true, prices: [(description: 'Book', unit: 'piece', netCents: 500, grossCents: 528)]),
      ]);
      await openNote(tester, purchases, billId: 'bill-9');
      await typeBill(tester, 'credit-note-take-0', '2');
      await tapBill(tester, 'credit-note-for-price-0');
      expect(textOf(tester, 'credit-note-total'), contains('0.00'), reason: 'the quantity of the other choice counts for nothing');
      await typeBill(tester, 'credit-note-price-0', '60.01');
      expect(find.text('At most €60.00'), findsOneWidget);
      await typeBill(tester, 'credit-note-number', 'AV-6');
      await tapBill(tester, 'credit-note-save');
      expect(purchases.notes, isEmpty);

      await tapBill(tester, 'credit-note-for-goods-0');
      expect(textOf(tester, 'credit-note-cents-0'), '€25.32', reason: 'two of five books at the price that is left of them');
      await tapBill(tester, 'credit-note-save');
      expect(purchases.notes.single.lines.single.priceOnly, isFalse);
    });

    testWidgets('one note credits the price of one line and goods of another', (tester) async {
      final purchases = NotePurchases([noteBill('bill-9', lines: const [books, noteBeans])]);
      await openNote(tester, purchases, billId: 'bill-9');
      await tapBill(tester, 'credit-note-for-price-0');
      await typeBill(tester, 'credit-note-price-0', '5');
      await typeBill(tester, 'credit-note-take-1', '5');
      expect(textOf(tester, 'credit-note-total'), contains('102.87'));
      await typeBill(tester, 'credit-note-number', 'AV-7');
      await tapBill(tester, 'credit-note-save');
      expect([for (final l in purchases.notes.single.lines) (l.priceOnly, l.grossCents)], [(true, 528), (false, 9759)]);
    });

    testWidgets('a bill that charges more than its order opens on the price, with the difference', (tester) async {
      final purchases = NotePurchases([noteBill('bill-1', lines: const [books])]);
      await openNewBill(tester, purchases: purchases, orders: _booksOrdered(), open: (context) => unawaited(showSupplierCreditNoteForm(context, 'ws', billId: 'bill-1')));
      expect(tester.widget<ChoiceChip>(billField('credit-note-for-price-0')).selected, isTrue);
      expect(textOf(tester, 'credit-note-total'), contains('5.28'));
    });
  });
}

/// Five books ordered and accepted at 12.00, billed by 'bill-1' at 13.00.
BillOrders _booksOrdered() {
  final order = PurchaseOrder(
    id: 'PO-2026-0009', reference: 'PO-2026-0009', supplierId: 's-1', supplierName: 'Agence Numa', state: PurchaseOrderState.received,
    currency: 'EUR', revision: 1,
    lines: [
      PurchaseOrderLine(
        lineNo: 1, serviceId: 'book', description: 'Book', quantity: 5, unit: 'piece', unitPriceCents: 1200, vatRatePercent: 5.5,
        receivedQuantity: ExactQuantity.parse('5')),
    ],
  );
  return BillOrders(
    [order],
    linked: order.id,
    bills: (_) async => OrderBills(order: order, receipts: const [], bills: [
      MatchBill(id: 'bill-1', reference: 'F-bill-1', approved: true, lines: [
        MatchBillLine(serviceId: 'book', description: 'Book', quantity: ExactQuantity.parse('5'), unit: 'piece', netCents: 6500),
      ]),
    ]),
  );
}

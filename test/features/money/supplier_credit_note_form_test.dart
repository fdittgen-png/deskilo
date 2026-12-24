// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Recording a supplier's credit note: what the form starts with, what it says the bill owes afterwards, what it refuses, and
// that a lost answer never records a second note.
import 'dart:async';

import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_note_form.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_note_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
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
}

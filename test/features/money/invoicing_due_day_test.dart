// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale at the counter is due the day it is made. On that day the invoice list,
// the desk table and the customer page say "Due today" quietly: nothing is late,
// no reminder is offered, nothing is to do and the amount is not yet due. The
// day after, the same invoice is one day late and a reminder is offered. An
// invoice with a part paid says its day and what is left of it.
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/application/customer_statement_of_page.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/customer_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _dueDay = DateTime(2026, 11, 10);
final _dayAfter = DateTime(2026, 11, 11);

/// An invoice of 100.00 issued and due on [_dueDay], as it stands on [today]
/// with [open] cents left. The reminder level is the one the rules give, as
/// the app fills it in.
Receivable _sold(DateTime today, {int open = 10000}) => Receivable(
  invoiceId: 'sold',
  customerId: 'exemple',
  customerName: 'SASU Exemple',
  number: '2026-0070',
  currency: 'EUR',
  totalMinor: 10000,
  openMinor: open,
  issuedOn: _dueDay,
  dueOn: _dueDay,
  stage: open == 10000 ? ReceivableStage.open : ReceivableStage.partlyPaid,
  reminderDueLevel: dueReminderLevel(
    issuedAt: _dueDay,
    reminderCount: 0,
    lastReminderOn: null,
    rules: DunningRules.defaults,
    at: (now: today, today: today),
    dueOn: _dueDay,
  ),
);

Finder _k(String key) => find.byKey(ValueKey(key));

/// The status chips inside the part of the page with [key]: words and tone.
List<(String, StatusTone)> _chips(WidgetTester tester, String key) => [
  for (final chip in tester.widgetList<StatusChip>(
    find.descendant(of: _k(key), matching: find.byType(StatusChip)),
  ))
    (chip.label, chip.tone),
];

/// Opens the invoicing home on [today] as a phone shows it, or as a desk does
/// when [wide]: what is owed and what is to do stand above the list.
Future<void> _home(
  WidgetTester tester,
  Receivable invoice,
  DateTime today, {
  required bool wide,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: InvoicingHome(
        wide: wide,
        data: InvoicingHomeData(
          receivables: [invoice],
          today: today,
          month: 'November',
          currency: 'EUR',
          mode: ReminderMode.byHand,
        ),
        actions: InvoicingHomeActions(
          onOpenInvoice: (_) {},
          onOpenCustomer: (_) {},
          onCustomerAction: (_, _) {},
          onTodo: (_) {},
          onRetry: (_) {},
          onNewInvoice: () {},
        ),
      ),
    ),
    size: wide ? const Size(1440, 1200) : const Size(390, 2400),
    overrides: standardTestOverrides(),
  );
  await tester.pumpAndSettle();
}

/// Opens the to-do list of a phone, which is closed under its count. With
/// nothing to do the tap has no effect.
Future<void> _openTodo(WidgetTester tester) async {
  await tester.tap(_k('invoicing-summary-review'));
  await tester.pumpAndSettle();
}

/// Turns the list of the home from customers to invoices.
Future<void> _byInvoice(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: _k('invoicing-view'), matching: find.text('Invoices')),
  );
  await tester.pumpAndSettle();
}

/// Opens the menu of the one row at the desk: whether it has "Remind".
Future<void> _expectRemindOnRow(WidgetTester tester, Matcher matcher) async {
  await tester.tap(_k('records-action-more'));
  await tester.pumpAndSettle();
  // The menu is open: its other entry is there either way.
  expect(_k('records-action-customer'), findsOneWidget);
  expect(_k('records-action-remind'), matcher);
}

/// Opens the page of the customer of [invoice] on [today].
Future<void> _customer(
  WidgetTester tester,
  Receivable invoice,
  DateTime today,
) async {
  await pumpApp(
    tester,
    CustomerPage(
      customerId: 'exemple',
      receivables: [invoice],
      today: today,
      mode: ReminderMode.byHand,
      statement: customerStatementOfPage(
        customerId: 'exemple',
        asOf: today,
        receivables: [invoice],
        unassigned: const [],
        ledgerCurrency: 'EUR',
      ),
      onOpenInvoice: (_) {},
      onAction: (_) {},
    ),
    size: const Size(390, 1600),
    overrides: standardTestOverrides(),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the invoice list on the due day: quiet, nothing overdue and '
      'nothing to do', (tester) async {
    await _home(tester, _sold(_dueDay), _dueDay, wide: false);
    // Owed, and none of it overdue.
    expect(_k('invoicing-summary-due-count-1'), findsOneWidget);
    expect(_k('invoicing-summary-overdue-count-0'), findsOneWidget);
    await _openTodo(tester);
    expect(_k('invoicing-todo-shareReminders'), findsNothing);
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-row-sold'), [
      ('Due today', StatusTone.neutral),
    ]);
  });

  testWidgets('the invoice list the day after: one day late, with a reminder '
      'to share', (tester) async {
    await _home(tester, _sold(_dayAfter), _dayAfter, wide: false);
    expect(_k('invoicing-summary-overdue-count-1'), findsOneWidget);
    await _openTodo(tester);
    expect(_k('invoicing-todo-shareReminders'), findsOneWidget);
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-row-sold'), [
      ('1 day late', StatusTone.due),
    ]);
  });

  testWidgets('the desk table on the due day: quiet, not yet due, nothing to '
      'do and no reminder on the row', (tester) async {
    await _home(tester, _sold(_dueDay), _dueDay, wide: true);
    expect(_k('invoicing-todo-shareReminders'), findsNothing);
    expect(_k('invoicing-owed-EUR-overdue'), findsNothing);
    expect(
      find.descendant(
        of: _k('invoicing-owed-EUR-notYetDue'),
        matching: find.textContaining('100.00'),
      ),
      findsOneWidget,
    );
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-state-sold'), [
      ('Due today', StatusTone.neutral),
    ]);
    await _expectRemindOnRow(tester, findsNothing);
  });

  testWidgets('the desk table the day after: one day late, with a reminder to '
      'share', (tester) async {
    await _home(tester, _sold(_dayAfter), _dayAfter, wide: true);
    expect(_k('invoicing-todo-shareReminders'), findsOneWidget);
    expect(_k('invoicing-owed-EUR-overdue'), findsOneWidget);
    expect(_k('invoicing-owed-EUR-notYetDue'), findsNothing);
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-state-sold'), [
      ('1 day late', StatusTone.due),
    ]);
    await _expectRemindOnRow(tester, findsOneWidget);
  });

  testWidgets('the desk table has a column for what goes with a state only where something does, and the action stands '
      'under its head', (tester) async {
    final details = find.textContaining(RegExp(r'^details$', caseSensitive: false));
    await _home(tester, _sold(_dayAfter), _dayAfter, wide: true);
    expect(details, findsNothing, reason: 'no customer has anything to say there');
    final head = find.textContaining(RegExp(r'^to do$', caseSensitive: false)).last;
    expect(
      tester.getTopLeft(find.widgetWithText(FilledButton, 'Remind').last).dx,
      moreOrLessEquals(tester.getTopLeft(head).dx, epsilon: 1),
    );
    await _byInvoice(tester);
    expect(details, findsNothing);
    await _home(tester, _sold(_dueDay, open: 4000), _dueDay, wide: true);
    expect(details, findsOneWidget);
  });

  testWidgets('the customer page: no reminder on the due day, one the day '
      'after', (tester) async {
    await _customer(tester, _sold(_dueDay), _dueDay);
    expect(_chips(tester, 'customer-page-invoice-sold'), [
      ('Due today', StatusTone.neutral),
    ]);
    expect(find.textContaining('Not yet due · '), findsOneWidget);
    expect(find.textContaining('Overdue · '), findsNothing);
    expect(_k('customer-page-action'), findsNothing);

    await _customer(tester, _sold(_dayAfter), _dayAfter);
    expect(_chips(tester, 'customer-page-invoice-sold'), [
      ('1 day late', StatusTone.due),
    ]);
    expect(find.textContaining('Overdue · '), findsOneWidget);
    expect(_k('customer-page-action'), findsOneWidget);
  });

  testWidgets('a part paid, on the due day: the day and what is left of it',
      (tester) async {
    final part = _sold(_dueDay, open: 4000);
    const words = 'Due today · Partly paid · €40.00 open';
    await _customer(tester, part, _dueDay);
    expect(_chips(tester, 'customer-page-invoice-sold'), [
      (words, StatusTone.neutral),
    ]);
    await _home(tester, part, _dueDay, wide: false);
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-row-sold'), [(words, StatusTone.neutral)]);
    // The desk says the same: the state is its one pill, the payment a word beside it.
    await _home(tester, part, _dueDay, wide: true);
    await _byInvoice(tester);
    expect(_chips(tester, 'invoicing-state-sold'), [
      ('Due today', StatusTone.neutral),
    ]);
    expect(tester.widget<Text>(_k('invoicing-state-detail-sold')).data, 'Partly paid · €40.00 open');
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the lines of a monthly statement, charges and payments apart, add up to the balance the page shows. Every
// amount here was worked out by hand before the code: fee 100.00 + day pass 24.70 + service 50.00 = 174.70 owed;
// 159.70 paid the month after leaves 15.00 open.
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/month_unbilled.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/domain/statement_movements.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The statement of [period] as the server sends it: [credits] is the sum of the account it counts.
Statement _statement(String period, {int fee = 0, int credits = 0}) => Statement(
  period: period,
  subscriptionPct: fee == 0 ? 0 : 50,
  feeCents: fee,
  includedHalfDays: 0,
  openDays: 21,
  usedHalfDays: 0,
  extraHalfDays: 0,
  overageCents: 0,
  creditsCents: credits,
  balanceCents: credits - fee,
);

/// An entry of the account; a [payment] is money received, anything else was bought.
LedgerEntry _entry(String id, int cents, {String period = '2026-05', bool payment = false, String? ownInvoice}) =>
    LedgerEntry(
      id: id,
      memberId: 'm-1',
      kind: payment ? LedgerKind.credit : LedgerKind.charge,
      category: payment ? LedgerCategory.payment : LedgerCategory.service,
      amountCents: cents,
      description: id,
      period: period,
      createdAt: DateTime.utc(2026, 5, 9),
      ownInvoiceNumber: ownInvoice,
    );

/// The month's invoice with its balance, and what of the month is on none.
PeriodSettlement _invoiced(InvoiceBalance balance, {MonthUnbilled? unbilled = _none}) {
  final invoice = Invoice(
    id: 'i-1', workspaceId: 'ws-1', memberId: 'm-1', number: 'F-1', issuedAt: DateTime.utc(2026, 6),
    title: 'May', lines: const [], totalCents: balance.totalCents, currency: 'EUR', memberName: 'Ana',
    memberAddress: '', workspaceName: 'Studio', workspaceAddress: '', issuerName: 'Studio', signature: '',
  );
  return (
    invoice: invoice, match: null, lifecycle: InvoiceLifecycle.open, balance: balance,
    monthRemainingCents: balance.remainingCents,
    documents: [(invoice: invoice, lifecycle: InvoiceLifecycle.open, balance: balance)],
    unbilled: unbilled,
  );
}

const MonthUnbilled _none = (chargesCents: 0, paymentsCents: 0, creditsCents: 0);
final _bought = [_entry('Day pass', 2470), _entry('Massage', 5000)];

/// The cents of each line by its id.
Map<String, int> _lines(Statement s, {List<LedgerEntry>? entries, PeriodSettlement? settlement}) =>
    {for (final m in statementMovements(s, entries: entries, settlement: settlement)) m.id: m.cents};

/// Fee and lines together.
int _sum(Statement s, Map<String, int> lines) => lines.values.fold(-s.feeCents, (a, b) => a + b);

void main() {
  final may = _statement('2026-05', fee: 10000, credits: -7470);

  test('a plan, a day pass and a service: each bought thing is a charge of its own, 174.70 owed', () {
    final lines = _lines(may, entries: _bought);
    expect(lines, {'Day pass': -2470, 'Massage': -5000});
    expect(_sum(may, lines), -17470);
    expect(
      statementMovements(may, entries: _bought).map((m) => m.kind).toSet(),
      {StatementMovementKind.charge},
      reason: 'nothing was paid',
    );
  });

  test('159.70 paid the month after: that month shows the payment, this one what is still open', () {
    final entries = [..._bought, _entry('Transfer', 15970, period: '2026-06', payment: true)];
    final june = _statement('2026-06');
    final after = _lines(june, entries: entries);
    expect(after, {'Transfer': 15970, 'used': -15970});
    expect(_sum(june, after), 0);

    final settled = _invoiced(
      const InvoiceBalance(totalCents: 17470, paidCents: 15970, creditedCents: 0, remainingCents: 1500),
    );
    final lines = _lines(may, entries: entries, settlement: settled);
    expect(lines, {'Day pass': -2470, 'Massage': -5000, 'paid': 15970});
    expect(_sum(may, lines), -1500);
    expect(monthBalanceCents(may.balanceCents, settled), -1500);
  });

  test('an overpayment: 200.00 paid for 174.70 leaves 25.30 in favour', () {
    final s = _statement('2026-05', fee: 10000, credits: -7470 + 2530);
    final settled = _invoiced(
      const InvoiceBalance(totalCents: 17470, paidCents: 17470, creditedCents: 0, remainingCents: 0),
      unbilled: (chargesCents: 0, paymentsCents: 2530, creditsCents: 0),
    );
    final lines = _lines(s, entries: [..._bought, _entry('Transfer', 20000, payment: true)], settlement: settled);
    expect(lines, {'Day pass': -2470, 'Massage': -5000, 'Transfer': 20000});
    expect(_sum(s, lines), 2530);
  });

  test('a credit note of 50.00 on the invoice leaves 124.70', () {
    final settled = _invoiced(
      const InvoiceBalance(totalCents: 17470, paidCents: 0, creditedCents: 5000, remainingCents: 12470),
    );
    final lines = _lines(may, entries: _bought, settlement: settled);
    expect(lines, {'Day pass': -2470, 'Massage': -5000, 'credited': 5000});
    expect(_sum(may, lines), -12470);
  });

  test('a credit note of its own, 20.00, paid back: both are said and nothing is left', () {
    final s = _statement('2026-07');
    final settled = _invoiced(
      const InvoiceBalance(totalCents: -2000, paidCents: 2000, creditedCents: 0, remainingCents: 0),
    );
    final lines = _lines(s, entries: const [], settlement: settled);
    expect(lines, {'credited': 2000, 'paid-back': -2000});
  });

  test('taxes the invoice adds are a line: 174.70 and 34.94 make 209.64', () {
    final settled = _invoiced(
      const InvoiceBalance(totalCents: 20964, paidCents: 0, creditedCents: 0, remainingCents: 20964),
    );
    final lines = _lines(may, entries: _bought, settlement: settled);
    expect(lines['invoice-rest'], -3494);
    expect(_sum(may, lines), -20964);
  });

  test('a pass with an invoice of its own is shown, and the month does not ask for it again', () {
    final s = _statement('2026-05');
    final lines = _lines(s, entries: [_entry('Pass', 15000, ownInvoice: 'F-9')]);
    expect(lines, {'Pass': -15000, 'own-invoice': 15000});
  });

  test('an account that was not read is one line that says so, never a payment', () {
    final movements = statementMovements(may);
    expect(movements.single.kind, StatementMovementKind.unread);
    expect(movements.single.cents, -7470);
  });

  test('a month whose part without a document is unknown states no line of the invoices', () {
    final settled = _invoiced(
      const InvoiceBalance(totalCents: 17470, paidCents: 0, creditedCents: 0, remainingCents: 17470),
      unbilled: null,
    );
    expect(_lines(may, entries: _bought, settlement: settled), {'Day pass': -2470, 'Massage': -5000});
  });
}

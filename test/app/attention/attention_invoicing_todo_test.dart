// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoicing "To do" on What needs you: one line per entry, counted as the
// To do card counts it, the month's credit notes apart from its invoices, and
// a payment a customer declared said once beside the decision on its event.
import 'package:deskilo/app/attention_sources/invoicing_todo_attention_source.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime.utc(2026, 12);

/// An open invoice of [customer], declared paid through [event] when given.
Receivable _open(String id, String customer, {String? event}) => Receivable(
  invoiceId: id,
  customerId: customer,
  customerName: customer,
  number: 'F-$id',
  currency: 'EUR',
  totalMinor: 1200,
  openMinor: 1200,
  issuedOn: _day,
  dueOn: _day.add(const Duration(days: 30)),
  stage: ReceivableStage.open,
  paymentDeclared: event != null,
  declaredEventId: event,
  declaredOn: event == null ? null : _day.add(const Duration(days: 2)),
);

List<Attention> _lines(
  List<Receivable> invoices, {
  List<ToInvoice> toInvoice = const [],
}) => attentionOfTodos(
  todoOf(invoices, toInvoice: toInvoice, mode: ReminderMode.byHand),
  invoices,
  mode: ReminderMode.byHand,
  holdsUnassigned: const {},
  monthRoute: '/invoices',
);

void main() {
  test('every entry of To do is one line with its count; the month\'s credit '
      'notes are a line apart, never netted into its invoices', () {
    final invoices = [
      _open('a', 'c1', event: 'e1'),
      _open('b', 'c2', event: 'e2'),
      _open('c', 'c3'),
      // A draft waits to be issued.
      Receivable(
        invoiceId: 'd',
        customerId: 'c4',
        customerName: 'c4',
        number: '',
        currency: 'EUR',
        totalMinor: 900,
        openMinor: 900,
        issuedOn: _day,
        stage: ReceivableStage.draft,
      ),
    ];
    const toInvoice = [
      (customerId: 'm1', currency: 'EUR', amountMinor: 1500),
      (customerId: 'm2', currency: 'EUR', amountMinor: 800),
      (customerId: 'm3', currency: 'EUR', amountMinor: -300),
    ];
    final todos = todoOf(
      invoices,
      toInvoice: toInvoice,
      mode: ReminderMode.byHand,
    );
    final lines = _lines(invoices, toInvoice: toInvoice);
    final counted = {
      for (final l in lines) '${l.action.name}/${l.subject}': l.count,
    };
    expect(counted, {
      'issue/invoicing': 2,
      'invoicingTodo/creditNotes': 1,
      for (final t in todos)
        if (t.kind != TodoKind.invoiceTheMonth)
          'invoicingTodo/${t.kind.name}': t.tally.count,
    });
    expect(counted['invoicingTodo/confirmPayments'], 2);
    expect(counted['invoicingTodo/issueDrafts'], 1);
    expect(lines.map((l) => l.waitingSince), everyElement(isNull));
  });

  test('a declared payment whose decision is already a line is said once', () {
    final invoices = [
      _open('a', 'c1', event: 'e1'),
      _open('b', 'c2', event: 'e2'),
    ];
    final decision = Attention(
      kind: AttentionKind.money,
      subject: 'payment',
      action: AttentionAction.decide,
      source: 'events',
      record: 'e1',
      waits: {'event:e1': _day},
    );
    final kept = withoutDoubles([decision, ..._lines(invoices)]);
    expect(kept.first, same(decision));
    final confirm = kept.singleWhere((l) => l.subject == 'confirmPayments');
    expect(confirm.count, 1, reason: 'e1 is the decision\'s; e2 is left');
    expect(confirm.waits.keys, ['event:e2']);
  });

  test('two invoices of one declaration keep the entry\'s count', () {
    final invoices = [
      _open('a', 'c1', event: 'e1'),
      _open('b', 'c1', event: 'e1'),
    ];
    final confirm = _lines(invoices)
        .singleWhere((l) => l.subject == 'confirmPayments');
    expect(confirm.count, 2);
    expect(confirm.waits, isEmpty);
  });
}

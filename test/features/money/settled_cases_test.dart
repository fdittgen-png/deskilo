// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One table of cases for the app, the demo and the server: what is still due on an invoice, what is to be paid back on
// its credit notes, and how the invoice ends (test/fixtures/settled_cases.json). The server answers them in pgTAP 962,
// which is generated from the same table.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_credit_note_refund.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/invoices.dart' show seededMoney;

/// The instant [day] days after the start of the cases.
DateTime _at(Object? day) => DateTime.utc(2026, 3, 1, 10).add(Duration(days: day! as int));

/// The match a case names as [json], on document [id].
InvoiceMatch _match(String id, Map<String, Object?> json, {String? resolution}) => InvoiceMatch(
  invoiceId: id,
  paidCents: json['cents']! as int,
  resolution: resolution ?? json['as']! as String,
  status: json['waits'] == true ? 'pending' : 'confirmed',
  matchedAt: _at(json['day']),
  writeoffAt: json['givenUp'] == null ? null : _at(json['givenUp']),
);

void main() {
  final fixture = jsonDecode(File('test/fixtures/settled_cases.json').readAsStringSync()) as Map<String, Object?>;

  for (final c in (fixture['cases']! as List).cast<Map<String, Object?>>()) {
    test(c['name']! as String, () async {
      final money = await seededMoney(matched: false);
      final first = money.invoices.single;
      money.invoices.clear();
      Invoice issue(String id, int cents, Object? day, {String? credits, Object? cancelled}) {
        final i = first.copyWith(
          id: id,
          number: id,
          totalCents: cents,
          issuedAt: _at(day),
          creditOfInvoiceId: credits,
          voidedAt: cancelled == null ? null : _at(cancelled),
        );
        money.invoices.add(i);
        return i;
      }

      final total = c['total'] as int?;
      final invoice = total == null ? null : issue('a', total, 0);
      final paid = c['paid'] as Map<String, Object?>?;
      if (paid != null) {
        money.invoiceMatchesStore['a'] = _match('a', paid);
        final kept = paid['kept'] as int?;
        if (kept != null) _keep(money, first.memberId, kept);
      }
      final notes = <Invoice>[];
      for (final (i, n) in (c['notes']! as List).cast<Map<String, Object?>>().indexed) {
        final id = 'n${i + 1}';
        notes.add(issue(id, -(n['cents']! as int), n['day'], credits: invoice?.id, cancelled: n['cancelled']));
        final back = n['back'] as Map<String, Object?>?;
        for (final p in ((n['parts'] ?? const <Object?>[]) as List).cast<Map<String, Object?>>()) {
          demoRefundPay(money, notes.last, amountCents: p['cents']! as int, way: RefundWay.fromWire(p['way']! as String));
        }
        if (back != null) money.invoiceMatchesStore[id] = _match(id, back, resolution: 'refunded');
      }

      final all = money.invoices;
      final matches = money.invoiceMatchesStore;
      if (invoice != null) {
        final balance = invoiceBalanceOf(invoice, matches['a'], all: all, matches: matches);
        expect(balance.stillDueCents, c['due'], reason: 'the app: still due');
        expect(demoStillDue(money, invoice), c['due'], reason: 'the demo: still due');
        if (c['balance'] case final Map<String, Object?> b) {
          final figures = demoInvoiceBalance(money, invoice);
          expect(
            {'paid': figures.paid, 'givenUp': figures.givenUp, 'waiting': figures.waiting},
            b,
            reason: 'the demo: paid, given up, waiting',
          );
        }
        final end = invoiceLifecycleOf(invoice, matches['a'], all: all, matches: matches);
        expect(end.name, c['end'], reason: 'the app: how it ends');
        expect(
          demoSettledByPayment(money, invoice),
          end == InvoiceLifecycle.paid || end == InvoiceLifecycle.settledWithCredit,
          reason: 'the demo: settled by its payment',
        );
      }
      expect(
        [for (final n in notes) creditNoteRefundDueCents(n, all: all, matches: matches)],
        c['refunds'],
        reason: 'the app: to pay back',
      );
      expect([for (final n in notes) demoRefundDue(money, n)], c['refunds'], reason: 'the demo: to pay back');
    });
  }
}

/// Books [cents] of invoice a's payment as a credit on the account of [memberId], as the demo's match does.
void _keep(DemoMoney money, String memberId, int cents) {
  money.creditsMade['kept'] = (paymentId: 'p', invoiceId: 'a');
  money.ledger.add(
    LedgerEntry(
      id: 'kept',
      memberId: memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.adjustment,
      amountCents: cents,
      description: 'Kept',
      period: '2026-03',
      createdAt: _at(2),
    ),
  );
}

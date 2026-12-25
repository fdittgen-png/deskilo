// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- an invoice paid at the till. The till offers the invoices still due in its currency, of the sale's customer
// when one is named, oldest first; an amount that is no amount or above what is due is said under its field and nothing
// is sent; a payment goes to the server under one request id with the invoice, the session, the amount and its tender, and
// what it answered is said (paid, still due, or waiting for its validation); a refusal is said in words (made-up values).
import 'dart:async' show TimeoutException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/till_invoice_payment_plan.dart';
import 'package:deskilo/features/money/domain/till_invoice_payment.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/till_invoice_payment_task.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Receivable _invoice(String id, {String customer = 'c1', String currency = 'EUR', int open = 3000, int day = 1}) => Receivable(
  invoiceId: id,
  customerId: customer,
  customerName: 'Ana',
  number: 'F-$id',
  currency: currency,
  totalMinor: 3000,
  openMinor: open,
  issuedOn: DateTime.utc(2026, 12, day),
  stage: open == 0 ? ReceivableStage.paid : ReceivableStage.open,
);

class _Port implements TillInvoicePaymentPort {
  _Port({this.error});

  Exception? error;
  final calls = <Map<String, Object?>>[];

  @override
  Future<TillInvoicePaid> pay(
    String workspaceId, {
    required String requestId,
    required String? sessionId,
    required String invoiceId,
    required int amountMinor,
    required TillInvoiceTender tender,
  }) async {
    calls.add({'ws': workspaceId, 'req': requestId, 'session': sessionId, 'invoice': invoiceId, 'amount': amountMinor, 'tender': tender});
    if (error case final e?) throw e;
    return const TillInvoicePaid(receiptId: 'r1', number: 'T-7', dueAfterMinor: 1000);
  }

  @override
  Future<TillInvoicePaid> reverse(String workspaceId, {required String requestId, required String? sessionId, required String receiptId, String? approvalId}) async {
    calls.add({'ws': workspaceId, 'req': requestId, 'session': sessionId, 'reverse': receiptId});
    if (error case final e?) throw e;
    return const TillInvoicePaid(receiptId: 'r2', number: 'T-8', dueAfterMinor: 3000);
  }
}

Future<void> _open(WidgetTester tester, _Port port, {List<Receivable>? invoices}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showTillInvoicePayment(
            context,
            workspaceId: 'w1',
            currency: 'EUR',
            port: port,
            sessionId: 's1',
            customerId: 'c1',
          ),
          child: const Text('open'),
        ),
      ),
    ),
    overrides: [invoicingReceivablesProvider.overrideWithValue(invoices ?? [_invoice('a')])],
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(const ValueKey('till-pay-invoice-invoice')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('till-pay-invoice-$id')).last);
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('till-pay-invoice-start')));
  await tester.tap(find.byKey(const ValueKey('till-pay-invoice-start')));
  await tester.pumpAndSettle();
}

void main() {
  group('the invoices offered', () {
    test('still due, in the currency, of the customer named, oldest first', () {
      final all = [
        _invoice('late', day: 9),
        _invoice('early', day: 2),
        _invoice('paid', open: 0),
        _invoice('usd', currency: 'USD'),
        _invoice('other', customer: 'c2', day: 5),
      ];
      expect(tillPayableInvoices(all, currency: 'EUR', customerId: 'c1').map((r) => r.invoiceId), ['early', 'late']);
      expect(tillPayableInvoices(all, currency: 'EUR').map((r) => r.invoiceId), ['early', 'other', 'late']);
    });

    test('an amount is one above zero and at most what is due', () {
      expect(tillInvoiceAmountProblem(null, 3000), TillInvoiceAmountProblem.notAnAmount);
      expect(tillInvoiceAmountProblem(0, 3000), TillInvoiceAmountProblem.notAnAmount);
      expect(tillInvoiceAmountProblem(3001, 3000), TillInvoiceAmountProblem.aboveDue);
      expect(tillInvoiceAmountProblem(3000, 3000), isNull);
    });

    test('the server answer is read as it is sent', () {
      final paid = TillInvoicePaid.fromJson({'receipt_id': 'r', 'number': 'T-1', 'due_after_minor': '250', 'replayed': true});
      expect((paid.number, paid.dueAfterMinor, paid.replayed), ('T-1', 250, true));
    });
  });

  testWidgets('a payment goes to the server with its invoice, session, amount and tender, and its receipt is said', (tester) async {
    final port = _Port();
    await _open(tester, port);
    await _choose(tester, 'a');
    await tester.enterText(find.byKey(const ValueKey('till-pay-invoice-amount')), '20');
    await _submit(tester);
    expect(port.calls, hasLength(1));
    expect(port.calls.single, containsPair('invoice', 'a'));
    expect(port.calls.single, containsPair('session', 's1'));
    expect(port.calls.single, containsPair('amount', 2000));
    expect(port.calls.single, containsPair('tender', TillInvoiceTender.cash));
    expect(find.textContaining('T-7'), findsOneWidget);
  });

  testWidgets('without an invoice, or with an amount above what is due, nothing is sent and the field says why', (tester) async {
    final port = _Port();
    await _open(tester, port);
    await _submit(tester);
    expect(find.text(_en.tillPayInvoiceChoose), findsOneWidget);
    await _choose(tester, 'a');
    await tester.enterText(find.byKey(const ValueKey('till-pay-invoice-amount')), '31');
    await _submit(tester);
    expect(find.textContaining(_en.tillPayInvoiceAboveDue('').split('(').first), findsOneWidget);
    expect(port.calls, isEmpty);
  });

  testWidgets('a refusal of the server is said in words and the form stays open', (tester) async {
    final port = _Port(error: const PostgrestException(message: 'nothing is due', code: DkCode.dkl18));
    await _open(tester, port);
    await _choose(tester, 'a');
    await tester.enterText(find.byKey(const ValueKey('till-pay-invoice-amount')), '10');
    await _submit(tester);
    expect(find.text(_en.refusalCounterInvoiceNothingDue), findsOneWidget);
    expect(find.byKey(const ValueKey('till-pay-invoice-start')), findsOneWidget);
  });

  testWidgets('a payment stopped after a lost answer may still be booked', (tester) async {
    final port = _Port(error: TimeoutException('no answer'));
    await _open(tester, port);
    await _choose(tester, 'a');
    await tester.enterText(find.byKey(const ValueKey('till-pay-invoice-amount')), '10');
    await _submit(tester);
    port.error = const PostgrestException(message: 'stopped', code: PgCode.queryCanceled);
    await _submit(tester);
    expect(port.calls.map((c) => c['req']).toSet(), hasLength(1));
    expect(port.calls, hasLength(2));
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
  });

  testWidgets('with no invoice still due, the till says so', (tester) async {
    await _open(tester, _Port(), invoices: [_invoice('paid', open: 0)]);
    expect(find.byKey(const ValueKey('till-pay-invoice-none')), findsOneWidget);
  });
}

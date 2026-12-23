// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The demo pays a credit note back as the server does: whole or in parts, or kept as credit for the next invoice, with
// the same refusals, one act per request id, and a second person where the business wants one.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/invoices.dart' show seededMoney;

void main() {
  late DemoMoney money;
  late Invoice note;
  late DateTime today;

  setUp(() async {
    money = await seededMoney(matched: false, events: FakeEventRepository());
    today = money.clock();
    note = money.invoices.single.copyWith(
      id: 'note',
      totalCents: -3000,
      issuedAt: today.subtract(const Duration(days: 3)),
    );
    money.invoices
      ..clear()
      ..add(note);
  });

  Future<void> pay(String request, {int? cents, DateTime? day, RefundWay? way}) => FakeInvoiceActionCommands(money)
      .settleCreditInvoice(note.id, requestId: request, amountCents: cents, day: day, way: way);

  int due() => creditNoteRefundDueCents(note, all: money.invoices, matches: money.invoiceMatchesStore);
  InvoiceLifecycle stage() => invoiceLifecycleOf(
    note,
    money.invoiceMatchesStore[note.id],
    all: money.invoices,
    matches: money.invoiceMatchesStore,
  );

  Matcher refused(String code, [String? details]) => throwsA(
    isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'details', details),
  );

  test('two parts: the rest stays open until everything is given back', () async {
    await pay('a', cents: 1000, day: today, way: RefundWay.cash);
    expect((due(), stage()), (2000, InvoiceLifecycle.open));
    await pay('b', cents: 2000, day: today, way: RefundWay.transfer);
    expect((due(), stage()), (0, InvoiceLifecycle.refunded));
    final parts = (await money.invoiceQueries.fetchCreditNoteRefunds(note.workspaceId))[note.id]!;
    expect([for (final p in parts) (p.amountCents, p.way, p.pending)], [
      (1000, RefundWay.cash, false),
      (2000, RefundWay.transfer, false),
    ]);
    await expectLater(pay('c', cents: 1), refused(DkCode.dki06));
  });

  test('kept as credit: no money goes out, the customer has a credit', () async {
    await pay('a', cents: 3000, day: today, way: RefundWay.credit);
    final entry = money.ledger.last;
    expect((entry.kind, entry.category, entry.amountCents), (LedgerKind.credit, LedgerCategory.adjustment, 3000));
    expect((due(), stage()), (0, InvoiceLifecycle.refunded));
  });

  test('a repeated request id pays once', () async {
    await pay('a', cents: 1000);
    await pay('a', cents: 1000);
    expect(due(), 2000);
  });

  test('the refusals', () async {
    await expectLater(pay('a', cents: 0), refused(DkCode.dkb02, 'refund_amount'));
    await expectLater(pay('b', cents: 3001), refused(DkCode.dk409));
    await expectLater(
      pay('c', cents: 1, day: today.add(const Duration(days: 1))),
      refused(DkCode.dkb02, 'refund_day_future'),
    );
    await expectLater(
      pay('d', cents: 1, day: today.subtract(const Duration(days: 4))),
      refused(DkCode.dkb02, 'refund_day_before'),
    );
    expect(money.invoiceMatchesStore, isEmpty);
  });

  test('where a second person decides, the payout waits and asks once', () async {
    money.refundPolicyConfigured = true;
    await expectLater(pay('a', cents: 1000), throwsA(isA<PendingValidationException>()));
    await expectLater(pay('a', cents: 1000), throwsA(isA<PendingValidationException>()));
    expect(due(), 3000);
    final receipt = await money.invoiceQueries.invoiceCommandOutcome(workspaceId: note.workspaceId, requestId: 'a');
    expect(receipt.state, CommandReceiptState.pending);
    await expectLater(pay('b', cents: 1000), refused(DkCode.dki06));
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo tells a person's credit notes as the server does: they are among the person's own finances, one with a total of
// zero is a credit note, and an invoice of zero stays an invoice. What was paid back is said, and a document read through an
// access to the invoices is told by the same rule.
import 'package:deskilo/core/demo/demo_finances.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoKesslerLindnerId;
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture fixture;

  setUp(() => fixture = DemoFixture.build(now: DateTime.utc(2026, 11, 2, 10))..becomePersona(DemoPersona.owner));

  /// Ada's credit note of the sample data, which credits an invoice of hers.
  Invoice sample() => fixture.money.invoices.singleWhere((i) => i.id == 'demo-credit-ada');
  FinanceInvoice own(String id) => demoFinanceOverview(fixture).invoices.singleWhere((i) => i.id == id);

  test('her credit note stands among her finances and is nothing to pay', () {
    expect(own('demo-credit-ada').state, FinanceState.refunded, reason: 'the sample data paid it back');

    fixture.money.invoiceMatchesStore.remove('demo-credit-ada');
    final note = own('demo-credit-ada');
    expect((note.totalCents, note.isCreditNote, note.state), (-2000, true, FinanceState.open));
    expect((note.toPay, note.payable, note.referenceToQuote), (false, false, null));
    expect(demoFinanceOverview(fixture).payable.map((i) => i.id), isNot(contains(note.id)));
  });

  test('one of zero is a credit note, an invoice of zero is an invoice, in the finances and in the activity', () async {
    fixture.money.invoices.addAll([
      sample().copyWith(id: 'zero-credit', number: 'CN-ZERO', totalCents: 0),
      sample().copyWith(id: 'zero-invoice', number: 'INV-ZERO', totalCents: 0, creditOfInvoiceId: null),
    ]);

    expect((own('zero-credit').isCreditNote, own('zero-invoice').isCreditNote), (true, false));
    expect(demoFinanceOverview(fixture).payable.map((i) => i.id), isNot(contains('zero-credit')));

    final rows = await everyActivityPage(
      (before) => demoActivityRepository(fixture).list(AccountActivityKind.invoices, before: before),
    );
    AccountActivity row(String id) => rows.singleWhere((r) => r.id == id);
    expect((row('zero-credit').isCreditNote, row('zero-invoice').isCreditNote), (true, false));
    expect(row('demo-credit-ada').isCreditNote, isTrue);
  });

  test('a credit note waits while its refund is approved, and then says it was paid back', () {
    InvoiceMatch refund(MatchStatus status) => InvoiceMatch(
      invoiceId: 'demo-credit-ada',
      paidCents: 2000,
      resolution: MatchResolution.refunded.wire,
      status: status.wire,
      matchedAt: DateTime.utc(2026, 11),
      byName: 'Ada Lindqvist',
    );
    fixture.money.invoiceMatchesStore['demo-credit-ada'] = refund(MatchStatus.pending);
    expect(own('demo-credit-ada').state, FinanceState.awaitingValidation);

    fixture.money.invoiceMatchesStore['demo-credit-ada'] = refund(MatchStatus.confirmed);
    expect(own('demo-credit-ada').state, FinanceState.refunded);
  });

  test('one read through an access to the invoices is a credit note too', () {
    final money = fixture.space(DemoSpaceKey.freelancer).money;
    final invoice = money.invoices.firstWhere((i) => i.memberId == demoKesslerLindnerId);
    money.invoices.add(invoice.copyWith(id: 'held-zero', number: 'KC-ZERO', totalCents: 0, creditOfInvoiceId: invoice.id));

    final held = demoFinanceOverview(fixture).billed.singleWhere((i) => i.id == 'held-zero');
    expect((held.billingOnly, held.isCreditNote), (true, true));
  });
}

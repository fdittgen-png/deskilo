// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the review proposes for a movement, with the amounts of a walk through
// five businesses: 3,200.00 for two named invoices, 2,352.63 for two others.
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_split_plan.dart';
import 'package:deskilo/features/money/domain/bank/bank_split_proposal.dart';
import 'package:flutter_test/flutter_test.dart';

/// An open invoice of [due] cents, issued on [day] October.
OpenInvoice _inv(String number, int due, {int day = 1, String customer = 'm1', String name = 'Atelier Nord', String currency = 'EUR'}) =>
    OpenInvoice(
      id: 'id-$number', number: number, memberId: customer, memberName: name, currency: currency,
      issuedAt: DateTime.utc(2026, 10, day), dueCents: due,
    );

/// An open movement of 20 October.
StoredBankLine _line(
  int cents, {
  String text = '',
  String payer = '',
  List<BillCandidate> bills = const [],
  List<RefundCandidate> refunds = const [],
}) => StoredBankLine(
  id: 'l', position: 1, bookingDate: DateTime.utc(2026, 10, 20), valueDate: DateTime.utc(2026, 10, 20),
  amountCents: cents, currency: 'EUR', status: BankLineStatus.open, remittance: text, counterpartyName: payer,
  billCandidates: bills, refundCandidates: refunds,
);

void main() {
  List<String> chosen(StoredBankLine line, List<OpenInvoice> open) =>
      [for (final p in BankSplitProposal.of(line, open).plan.parts) p.number];

  group('money in', () {
    test('the numbers in the text come first, and both are chosen when they are the amount', () {
      final open = [_inv('INV-0001', 5000), _inv('INV-0099', 53600, day: 9), _inv('INV-0098', 266400, day: 8)];
      final p = BankSplitProposal.of(_line(320000, text: 'INV-0098 INV-0099'), open);
      expect([for (final i in p.candidates) i.number], ['INV-0098', 'INV-0099', 'INV-0001']);
      expect([for (final x in p.plan.parts) x.number], ['INV-0098', 'INV-0099']);
      expect((p.isChosen, p.plan.unallocatedCents), (true, 0));
    });

    test('without a number the payer\'s invoices that are the amount are chosen', () {
      final open = [_inv('A1', 155920), _inv('A2', 40000, day: 2), _inv('A3', 79343, day: 3)];
      expect(chosen(_line(235263, payer: 'ATELIER NORD SARL'), open), ['A1', 'A3']);
      expect(chosen(_line(235263, text: 'A3', payer: 'x'), open), ['A3', 'A1'], reason: 'a named one leads its set');
    });

    test('no exact set, or two of them, chooses nothing', () {
      expect(chosen(_line(9999, payer: 'Atelier Nord'), [_inv('A1', 5000), _inv('A2', 5000)]), isEmpty);
      expect(chosen(_line(5000, payer: 'Atelier Nord'), [_inv('A1', 5000), _inv('A2', 5000)]), isEmpty);
      expect(chosen(_line(5000, text: 'A1'), [_inv('A1', 8000)]), isEmpty, reason: 'a part payment is the person\'s word');
    });

    test('two customers of one name are not taken for one', () {
      final open = [_inv('A1', 3000), _inv('B1', 2000, customer: 'm2')];
      final p = BankSplitProposal.of(_line(5000, payer: 'Atelier Nord'), open);
      expect(p.candidates, hasLength(2));
      expect(p.isChosen, isFalse);
    });

    test('a set is looked for among the twelve oldest, with at most four of them', () {
      final open = [for (var n = 1; n <= 13; n++) _inv('A$n', 100 * (1 << n), day: n)];
      expect(chosen(_line(200 + 400 + 800 + 1600, payer: 'Atelier Nord'), open), ['A1', 'A2', 'A3', 'A4']);
      expect(chosen(_line(200 + 400 + 800 + 1600 + 3200, payer: 'Atelier Nord'), open), isEmpty);
      expect(chosen(_line(100 * (1 << 13), payer: 'Atelier Nord'), open), isEmpty);
    });

    test('the marks say why a candidate fits', () {
      final m = BankCandidateMarks.of(_line(5000, text: 'pays A-1.', payer: 'Nord'), _inv('A-1', 5000, day: 18), freeCents: 5000);
      expect(m.marks, {BankCandidateMark.amountEqual, BankCandidateMark.numberInText, BankCandidateMark.samePayer});
      expect(m.daysApart, 2);
      final none = BankCandidateMarks.of(_line(5000, text: 'A-10', payer: 'Sud'), _inv('A-1', 4000), freeCents: 5000);
      expect(none.marks, isEmpty);
    });

    test('a structured reference is a mark of its own', () {
      final invoice = OpenInvoice(id: 'i', number: 'X', memberName: 'Ada', currency: 'EUR',
          issuedAt: DateTime.utc(2026, 10), dueCents: 1, frozenRf: 'RF18539007547034');
      final m = BankCandidateMarks.of(_line(5000, text: 'RF18539007547034'), invoice, freeCents: 5000);
      expect(m.marks, {BankCandidateMark.referenceEqual});
    });

    test('the list to add from is searched, oldest first, one group per customer', () {
      const plan = BankSplitPlan(currency: 'EUR', freeCents: 9000);
      final open = [
        _inv('A2', 100, day: 5), _inv('A1', 100, day: 2), _inv('B1', 100, day: 3, customer: 'm2'),
        _inv('C1', 100, customer: 'm3', name: 'Zoé'), _inv('D1', 100, currency: 'CHF'),
      ];
      List<String> list(BankSplitPlan p, String q) => [
        for (final g in addableInvoices(p, open, query: q)) '${g.customerId}: ${[for (final i in g.invoices) i.number].join(' ')}',
      ];
      expect(list(plan, 'atelier'), ['m1: A1 A2', 'm2: B1']);
      expect(list(plan, 'zoe'), ['m3: C1']);
      expect(list(plan, 'b1'), ['m2: B1']);
      expect(list(plan.add(open[1]), ''), ['m3: C1', 'm2: B1', 'm1: A2'], reason: 'all but the chosen one, of every customer');
    });
  });

  group('money out', () {
    const bill = BillCandidate(obligationId: 'o1', revision: 1, supplier: 'Papier SA', amountCents: 9759,
        remainingCents: 9759, reference: 'F-77');
    const refund = RefundCandidate(invoiceId: 'cn', number: 'INV-2026-0004', customer: 'Ada', amountCents: 9759);
    BankOutProposal of(StoredBankLine line) => BankOutProposal.of(BankWorkList([line], const [], windowDays: 30).items.single);

    test('a number in the text chooses the bill or the refund', () {
      final a = of(_line(-9759, text: 'refund INV-2026-0004', bills: [bill], refunds: [refund]));
      expect((a.refund, a.bill, a.chosen), (refund, null, true));
      final b = of(_line(-9759, text: 'F-77', bills: [bill], refunds: [refund]));
      expect((b.refund, b.bill, b.chosen), (null, bill, true));
    });

    test('the amount alone proposes and does not choose; two numbers propose nothing', () {
      final a = of(_line(-9759, refunds: [refund]));
      expect((a.refund, a.chosen), (refund, false));
      final b = of(_line(-9759, payer: 'Papier SA', bills: [bill]));
      expect((b.bill, b.chosen), (bill, false));
      final both = of(_line(-9759, text: 'F-77 INV-2026-0004', bills: [bill], refunds: [refund]));
      expect((both.bill, both.refund, both.chosen), (null, null, false));
    });
  });
}

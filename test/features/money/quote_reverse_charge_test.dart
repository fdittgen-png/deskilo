// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4855 -- a quote to a business that self-assesses the tax: its frozen lines are reverse-charged at no tax, and its
// document says why, in the words the invoice it becomes prints; a quote taxed at the rate says nothing of the kind.
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _workshop = StandaloneLine(
  description: 'Workshop day',
  quantity: '1',
  unitCode: 'day',
  unitLabel: 'd',
  unEceCode: 'DAY',
  unitPrice: '650',
);

/// The sent revision of a quote for one workshop day, its lines frozen in the category [category] gives.
QuoteRevision _sent(String category) {
  final quotes = FakeCustomerQuoteRepository(clock: () => DateTime(2026, 5, 13))
    ..vatCategoryOf = ((_, _, _) => category)
    ..seedSent(
      'ws',
      subjectId: 'buyer',
      lines: const [_workshop],
      issuedOn: DateTime(2026, 5, 13),
      validUntil: DateTime(2026, 6, 12),
    );
  return quotes.view('ws', quotes.of('ws').single).current!;
}

void main() {
  final reference = ActiveTaxReference.current;
  const seller = 'FR';

  test('a reverse-charged quote charges no tax and states the reverse-charge mention', () {
    final rev = _sent(uncl5305ReverseCharge);
    expect(rev.totals!.totalCents, 65000);
    expect(rev.frozen.single.vatPercent, 0);
    final reason = quoteExemptionReason(const ReportStrings(), rev, sellerCountry: seller, reference: reference);
    expect(reason, isNotEmpty);
    expect(reason, reverseChargeMention(seller, asOf: '2026-05-13', reference: reference, rules: installedNationalInvoiceRules));
  });

  test('a quote in another language than the seller says it in that language too', () {
    final reason = quoteExemptionReason(
      const ReportStrings(localeName: 'en'),
      _sent(uncl5305ReverseCharge),
      sellerCountry: seller,
      reference: reference,
    );
    expect(reason.split('\n'), [
      reverseChargeMention(seller, reference: reference, rules: installedNationalInvoiceRules),
      const ReportStrings().noVatReverseCharge,
    ]);
  });

  test('a quote taxed at the rate states no reverse-charge mention', () {
    final rev = _sent('');
    expect(rev.totals!.totalCents, 78000);
    expect(quoteExemptionReason(const ReportStrings(), rev, sellerCountry: seller, reference: reference), isEmpty);
  });
}

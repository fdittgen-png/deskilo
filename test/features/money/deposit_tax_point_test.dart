// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day of the VAT of a deposit invoice in Germany and Austria, and by the rule recorded for Spain, where the app makes no
// such invoice yet: nothing while it is unpaid, and each part on the day of its money. The server's figures for the same walks are in pgTAP 933.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

/// An invoice of 300.00 with 20 % VAT, issued by a business in [country] on 5 December 2026; a deposit unless [asked] is off.
Invoice _invoice(String country, {bool asked = true, int cents = 30000}) {
  final line = dueLine('general', cents, 20, '2026-12-05', deposit: asked ? {'role': 'asked', 'for': 'service'} : null);
  return Invoice(
    id: 'i',
    workspaceId: 'w',
    memberId: 'm',
    number: 'D-1',
    issuedAt: DateTime(2026, 12, 5, 12),
    title: 'Deposit',
    lines: [line],
    totalCents: cents,
    currency: 'EUR',
    memberName: 'Kunde',
    memberAddress: '',
    workspaceName: 'Haus',
    workspaceAddress: '',
    issuerName: '',
    signature: '',
    legalSnapshot: {'seller_country': country, 'vat_exigibility': 'invoice'},
  );
}

/// The day of the month and the amount of each part of [invoice], under the choice [option] of its business.
List<(DateTime, int)> _stated(Invoice invoice, List<TaxPointPayment> payments, {bool cash = false}) {
  final country = invoice.legalSnapshot!['seller_country']! as String;
  final policy = vatTaxPointPolicy(country, reference: ActiveTaxReference.current);
  final basis = cash ? VatTaxPointBasis(VatTaxPointRule.receipt, policy.cashBackstop) : VatTaxPointBasis(policy.standard);
  return [
    for (final a in taxPointsOf(invoice, payments, basis: basis, reference: ActiveTaxReference.current, dayOf: dueDay))
      (a.on, a.grossCents),
  ];
}

void main() {
  final january = TaxPointPayment(DateTime(2027, 1, 8, 9), 12000);
  final march = TaxPointPayment(DateTime(2027, 3, 2, 9), 18000);
  for (final country in ['DE', 'AT', 'ES']) {
    for (final cash in [false, true]) {
      test('$country${cash ? ', cash accounting' : ''}: a deposit is dated by its money', () {
        expect(_stated(_invoice(country), const [], cash: cash), isEmpty);
        expect(_stated(_invoice(country), [january], cash: cash), [(DateTime(2027, 1, 8), 12000)]);
        expect(_stated(_invoice(country), [january, march], cash: cash), [
          (DateTime(2027, 1, 8), 12000),
          (DateTime(2027, 3, 2), 18000),
        ]);
      });
    }

    test('$country: its credit note counts when the money goes back, and an ordinary invoice keeps its day', () {
      expect(_stated(_invoice(country, cents: -30000), const []), isEmpty);
      expect(_stated(_invoice(country, cents: -30000), [TaxPointPayment(DateTime(2027, 3, 2, 9), 30000)]), [(DateTime(2027, 3, 2), -30000)]);
      expect(_stated(_invoice(country, asked: false), [january]), [(DateTime(2026, 12, 5), 30000)]);
    });
  }

  test('the United Kingdom keeps the invoice as the day of the tax', () {
    expect(_stated(_invoice('GB'), const []), [(DateTime(2026, 12, 5), 30000)]);
  });
}

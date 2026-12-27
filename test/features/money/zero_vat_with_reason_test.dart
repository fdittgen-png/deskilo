// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that charges VAT may send a document without any, when each amount says why it bears none. Without a reason the
// document stays: a rate that was never set up looks the same.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/building_abroad_documents.dart';
import '../../helpers/credit_note_without_vat_documents.dart';

/// Whether the check holds back a document of [cents] by an Italian business that charges VAT, for want of VAT: its totals
/// are [totals], and the customer states [buyerReason].
bool _held(int cents, List<InvoiceVatTotal> totals, {String buyerReason = ''}) {
  final document = documentWithoutVat('IT', noVatReasons['reverse charge']!, [abroadLine(cents)]);
  final invoice = document.copyWith(
    vatTotals: totals,
    buyerParty: document.buyerParty!.copyWith(taxExemptionReason: buyerReason),
  );
  return checkEInvoiceReadiness(
    account: installedInvoiceAccount(),
    invoice: invoice,
    seller: invoice.sellerParty!,
    buyer: invoice.buyerParty!,
    reference: ActiveTaxReference.current,
  ).blocking.contains(EInvoiceGap.vatNotSupported);
}

/// The total of [cents] at no VAT in [category], with the frozen [reason].
InvoiceVatTotal _zero(String category, int cents, {String reason = ''}) => InvoiceVatTotal(
  percent: 0,
  category: category,
  grossCents: cents,
  netCents: cents,
  vatCents: 0,
  exemptionReason: reason,
);

void main() {
  for (final (what, cents) in [('invoice', 4000), ('credit note', -4000)]) {
    group('the $what of a business that charges VAT', () {
      test('goes where the customer owes the VAT', () => expect(_held(cents, [_zero('AE', cents)]), isFalse));

      test('goes for a customer outside the Union', () => expect(_held(cents, [_zero('G', cents)]), isFalse));

      test('goes with the reason of its exempt rate', () {
        expect(_held(cents, [_zero('E', cents, reason: 'Exempt under art. 132')]), isFalse);
      });

      test('goes with the reason the exempt customer gave', () {
        expect(_held(cents, [_zero('E', cents)], buyerReason: 'Embassy'), isFalse);
      });

      test('stays without a reason, as when no rate was set up', () {
        expect(_held(cents, [_zero('E', cents)]), isTrue);
        expect(_held(cents, [_zero('S', cents)]), isTrue);
        expect(_held(cents, const []), isTrue);
      });

      test('stays when only a part of it says why', () {
        expect(_held(cents, [_zero('AE', cents ~/ 2), _zero('E', cents ~/ 2)]), isTrue);
      });
    });
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the paper of a French seller says about the day its tax falls due: the
// preview says what the issued invoice will say, for goods, for services and
// for both on one invoice.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

const _services = 'TVA sur les prestations de services acquittée sur les encaissements.';
const _everything = 'TVA acquittée sur les encaissements.';
const _byInvoices = "Option pour le paiement de la taxe d'après les débits.";

/// A business of [country] that charges VAT; [chose] is its own choice of the day, none when it never chose.
Workspace _business({String country = 'FR', String? chose}) => Workspace(
  id: 'ws', name: 'Atelier du Marché', countryCode: country, currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'fr', environment: 'prod',
  vatRegime: 'vat_registered', vatId: country == 'FR' ? 'FR32732829320' : '', invoiceLegal: {'vat_exigibility': ?chose},
);

/// The three kinds of invoice by name, each with the lines it holds.
final _kinds = {
  'goods': [dueLine('goods', 60000, 20, '2026-12-27')],
  'services': [dueLine('general', 60000, 20, '2026-12-27')],
  'both': [dueLine('goods', 60000, 20, '2026-12-27'), dueLine('general', 60000, 20, '2026-12-27')],
};

/// The invoice of [lines] issued on [day] as [legal] froze it.
Invoice _issued(List<InvoiceLine> lines, {DateTime? day, Map<String, Object?> legal = goodsApart}) =>
    dueInvoice('F-1', day ?? DateTime(2026, 12, 27), lines, legal: legal);

/// The same document before it is issued: no number, nothing frozen.
Invoice _preview(List<InvoiceLine> lines, {DateTime? day}) =>
    _issued(lines, day: day).copyWith(id: '', number: '', legalSnapshot: null);

/// Every placeholder of [invoice] as the paper of [business] reads it.
Map<String, Object?> _data(Invoice invoice, {Workspace? business}) => invoiceReportData(
  const ReportStrings(),
  invoice,
  proforma: false,
  copy: false,
  workspace: business ?? _business(),
  reference: ActiveTaxReference.current,
);

/// The sentence about the day of the tax.
Object? _sentence(Invoice invoice, {Workspace? business}) => _data(invoice, business: business)['vat_exigibility_mention'];

void main() {
  group('the preview says what the issued invoice says', () {
    const said = {'goods': '', 'services': _everything, 'both': _services};
    for (final MapEntry(key: kind, value: lines) in _kinds.entries) {
      test(kind, () {
        expect(_sentence(_issued(lines)), said[kind]);
        expect(_sentence(_preview(lines)), said[kind]);
      });
    }

    test('before the rule of the goods was in force both say one sentence for everything', () {
      final before = DateTime(2026, 12, 20);
      for (final lines in _kinds.values) {
        expect(_sentence(_issued(lines, day: before, legal: oneRule)), _everything);
        expect(_sentence(_preview(lines, day: before)), _everything);
      }
    });

    test('a seller who chose invoices and a German seller read what they read', () {
      for (final lines in _kinds.values) {
        expect(_sentence(_preview(lines), business: _business(chose: 'invoice')), _byInvoices);
        expect(
          _sentence(_preview(lines), business: _business(country: 'DE', chose: 'payment')),
          'Umsatzsteuer nach vereinnahmten Entgelten (Ist-Versteuerung).',
        );
      }
    });

    test('an invoice issued before the legal facts were frozen keeps its sentence', () {
      expect(_sentence(_issued(_kinds['both']!).copyWith(legalSnapshot: null)), _everything);
    });

    test('nothing else of the paper reads the day', () {
      Map<String, Object?> rest(DateTime day) => _data(_preview(_kinds['both']!, day: day))
        ..removeWhere((key, _) => const {'vat_exigibility_mention', 'issued'}.contains(key));
      expect(rest(DateTime(2026, 12, 27)), rest(DateTime(2026, 12, 20)));
    });
  });
}

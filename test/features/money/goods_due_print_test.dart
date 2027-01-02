// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the paper of a French seller says about the day its tax falls due: the
// preview says what the issued invoice will say, for goods, for services and
// for both on one invoice.
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/report_placeholder.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_sheet_mentions.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import 'goods_due_fixture.dart';

const _services = 'TVA sur les prestations de services acquittée sur les encaissements.';
const _everything = 'TVA acquittée sur les encaissements.';
const _byInvoices = "Option pour le paiement de la taxe d'après les débits.";

/// A business of [country] that charges VAT; [chose] is its own choice of the day, none when it never chose, and [legal]
/// what else it states about itself.
Workspace _business({String country = 'FR', String? chose, Map<String, Object?> legal = const {}}) => Workspace(
  id: 'ws', name: 'Atelier du Marché', countryCode: country, currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'fr', environment: 'prod',
  vatRegime: 'vat_registered', vatId: country == 'FR' ? 'FR32732829320' : '', invoiceLegal: {'vat_exigibility': ?chose, ...legal},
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

/// The text of the PDF the app builds of [invoice] with [template], its line breaks taken out: the invoice [of] a business,
/// due on [dueAt], with the regrouped invoices [annexes] behind it.
Future<String> _print(
  WidgetTester tester,
  Invoice invoice,
  InvoicePdfTemplate template, {
  Workspace? of,
  DateTime? dueAt,
  List<Invoice> annexes = const [],
  bool proforma = false,
}) async {
  Uint8List? bytes;
  final business = (of ?? _business()).copyWith(featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': template.layouts.isNotEmpty, 'letterStandard': false,
  });
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('go'),
        onPressed: () async {
          InvoicePdfFileOptions optionsOf(DateTime? dueAt, [List<RegroupedInvoice> behind = const []]) =>
              InvoicePdfFileOptions(
                reference: ActiveTaxReference.current, workspace: business, template: template,
                dueAt: dueAt, annexInvoices: behind, proforma: proforma,
              );
          final options = optionsOf(
              dueAt, [for (final annex in annexes) (invoice: annex, options: optionsOf(annex.dueOn))]);
          final pdf = await buildInvoicePdfFile(context, invoice, options);
          bytes = Uint8List.fromList(pdf.bytes);
        },
        child: const Text('go'),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('go')));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return pdfPageLines(bytes!).join(' ').replaceAll(RegExp(r'\s+'), ' ');
}

/// How often [text] says [sentence].
int _times(String text, String sentence) => sentence.allMatches(text).length;

/// The invoice of a business that never designed one, and the same with the shipped bands as its own design.
final _designs = {
  'the plain sheet': InvoicePdfTemplate.empty,
  'the shipped bands': defaultInvoiceTemplate(lookupAppLocalizations(const Locale('fr'))),
};

/// What a French business states about itself beside its tax.
const _stated = {
  'legal_form': 'SARL au capital de 8000 EUR',
  'payment_terms': 'Paiement sous 45 jours.',
  'escompte': 'Pas escompte.',
  'late_penalty': 'Retard au taux de 12 %.',
  'recovery_indemnity': 'Forfait de recouvrement 40 EUR.',
  'insurance': 'Assurance MAAF 4711.',
  'special_mentions': 'Artisan inscrit au registre.',
};

/// The buyer of [_complete]: a business with numbers and an order of its own.
const _buyer = InvoiceParty(
  name: 'Client Martin', city: 'Lyon', country: 'FR', vatId: 'FR40303265045', legalId: '303265045',
  orderReference: 'BC-77', reference: 'SERV-9',
);

/// The facts an invoice froze, with [late] as its line on late penalties.
Map<String, Object?> _frozen(Map<String, Object?> due, {String late = 'Retard au taux de 12 %.'}) => {
  ...due, ..._stated, 'buyer_capacity': 'business', 'clauses': {..._stated, 'late_penalty': late},
};

/// An invoice with a value for every line required by law.
Invoice _complete() => _issued(_kinds['services']!, legal: _frozen(goodsApart)).copyWith(buyerParty: _buyer);

void main() {
  setUpAll(initializeDateFormatting);

  group('the sheet without a design', () {
    final plain = _designs['the plain sheet']!;

    for (final MapEntry(key: design, value: template) in _designs.entries) {
      for (final MapEntry(key: kind, value: lines) in _kinds.entries) {
        testWidgets('$design says the sentence of $kind once', (tester) async {
          final text = await _print(tester, _issued(lines), template);
          final sentence = '${_sentence(_issued(lines))}';
          expect(text, contains('F-1'));
          sentence.isEmpty
              ? expect(text, isNot(contains('encaissements')))
              : expect(_times(text, sentence), 1, reason: text);
        });
      }

      testWidgets('$design follows a seller who chose invoices', (tester) async {
        final text = await _print(tester, _issued(_kinds['both']!, legal: byInvoices), template);
        expect(_times(text, _byInvoices), 1, reason: text);
      });

      testWidgets('$design follows a German seller', (tester) async {
        final text = await _print(tester, _preview(_kinds['services']!), template,
            of: _business(country: 'DE', chose: 'payment'));
        expect(_times(text, 'Umsatzsteuer nach vereinnahmten Entgelten (Ist-Versteuerung).'), 1, reason: text);
      });

      testWidgets('$design says why a seller charges no VAT, and no day', (tester) async {
        final exempt = _business().copyWith(vatRegime: 'exempt', vatId: '');
        final invoice = _preview([dueLine('general', 60000, 0, '2026-12-27')]);
        final reason = '${_data(invoice, business: exempt)['exemption_reason']}';
        final text = await _print(tester, invoice, template, of: exempt);
        expect(reason, isNotEmpty);
        expect(_times(text, reason), 1, reason: text);
        expect(text, isNot(contains('encaissements')));
      });

      testWidgets('$design says every line required by law once', (tester) async {
        final text = await _print(tester, _complete(), template,
            of: _business(legal: _stated), dueAt: DateTime(2027, 2, 10));
        for (final line in [
          ..._stated.values, _everything, 'Échéance 10 févr. 2027', 'Votre commande BC-77', 'Votre référence SERV-9',
          'Numéro de TVA: FR32732829320', 'Numéro de TVA: FR40303265045',
        ]) {
          expect(_times(text, line), 1, reason: '$line in $text');
        }
      });
    }

    testWidgets('names the paper, its references and its customer, then the total and the legal reasons', (tester) async {
      final text = await _print(tester, _complete(), plain,
          of: _business(legal: _stated), dueAt: DateTime(2027, 2, 10));
      final places = [
        for (final line in [
          'SARL au capital', 'FR32732829320', 'Échéance', 'BC-77', 'SERV-9', 'FR40303265045', 'Total TTC', _everything,
        ])
          text.indexOf(line),
      ];
      expect(places, isNot(contains(-1)), reason: text);
      expect(places, [...places]..sort());
    });

    testWidgets('prints a text longer than a page to its last word', (tester) async {
      final long = [for (var i = 1; i <= 1500; i++) 'mot$i'].join(' ');
      final invoice = _issued(_kinds['both']!, legal: _frozen(goodsApart)).copyWith(
        legalSnapshot: {..._frozen(goodsApart), 'special_mentions': long},
      );
      final text = await _print(tester, invoice, plain, of: _business(legal: {..._stated, 'special_mentions': long}));
      expect(
        [for (final word in RegExp(r'\bmot\d+\b').allMatches(text)) word[0]],
        long.split(' '),
        reason: 'every word once and in order, over as many pages as it takes',
      );
      expect(_times(text, _services), 1);
    });

    test('has a line for every legal text a shipped design prints', () {
      final l10n = lookupAppLocalizations(const Locale('fr'));
      final letter = defaultLetterLayoutXml('invoice', const LetterStrings());
      final bands = defaultInvoiceTemplate(l10n);
      final designed = '$letter ${bands.header} ${bands.body} ${bands.footer}';
      final data = {for (final field in ReportPlaceholder.values) field.key: '<${field.key}>'};
      final said = plainSheetMentions(data, l10n: l10n, printed: _complete(), creditReason: '').join('\n');
      const inTheHeadOrTheTotals = {
        'number', 'workspace_address', 'client_address', 'period', 'issued', 'issued_by', 'replaces',
        'total', 'charges', 'net_total', 'vat_total', 'paid_so_far', 'credited', 'remaining_to_pay',
      };
      // How to pay and where the customer sat: a service of the design, which no law asks of an invoice.
      const notRequired = {
        'iban', 'bic', 'account_holder', 'invoice_reference', 'client_member_number', 'site_name', 'usage_sites',
      };
      final left = {
        for (final field in ReportPlaceholder.values)
          if (designed.contains('{{ ${field.key} }}') && !said.contains('<${field.key}>')) field.key,
      };
      expect(left.difference(notRequired), inTheHeadOrTheTotals);
    });

    testWidgets('says why a credit note was issued once', (tester) async {
      final note = _issued([dueLine('general', -60000, 20, '2026-12-27')])
          .copyWith(creditOfInvoiceId: 'F-0', correctionReason: 'Bureau fermé.');
      expect(_times(await _print(tester, note, plain), 'Bureau fermé.'), 1);
    });

    testWidgets('a proforma and a voided invoice say what the designed ones say', (tester) async {
      final voided = _issued(_kinds['services']!).copyWith(voidedAt: DateTime(2026, 12, 28));
      for (final template in _designs.values) {
        expect(_times(await _print(tester, _preview(_kinds['services']!), template, proforma: true), _everything), 1);
        expect(_times(await _print(tester, voided, template), _everything), 1);
      }
    });

    for (final MapEntry(key: design, value: template) in _designs.entries) {
      testWidgets('an invoice regrouped behind $design says its own lines', (tester) async {
        final source = _issued(_kinds['services']!, legal: _frozen(byInvoices, late: 'Retard au taux de 9 %.'))
            .copyWith(id: 'F-0', number: 'F-0', dueOn: DateTime(2027, 3, 3));
        final front = _issued(_kinds['both']!, legal: _frozen(goodsApart));
        final text = await _print(tester, front, template, annexes: [source], dueAt: DateTime(2027, 2, 10));
        for (final line in [
          _services, _byInvoices, 'Retard au taux de 12 %.', 'Retard au taux de 9 %.',
          'Échéance 10 févr. 2027', 'Échéance 3 mars 2027',
        ]) {
          expect(_times(text, line), 1, reason: '$line in $text');
        }
        expect(text.indexOf(_byInvoices), greaterThan(text.indexOf(_services)));
      });
    }
  });

  group('the printed invoice', () {
    final designs = {
      'the shipped bands': defaultInvoiceTemplate(lookupAppLocalizations(const Locale('fr'))),
      'the letter': InvoicePdfTemplate(layouts: {'invoice': defaultLetterLayoutXml('invoice', const LetterStrings())}),
    };
    const said = {'goods': null, 'services': _everything, 'both': _services};
    for (final MapEntry(key: design, value: template) in designs.entries) {
      for (final MapEntry(key: kind, value: lines) in _kinds.entries) {
        testWidgets('$kind on $design', (tester) async {
          final text = await _print(tester, _issued(lines), template);
          expect(text, contains('F-1'));
          final sentence = said[kind];
          sentence == null ? expect(text, isNot(contains('encaissements'))) : expect(text, contains(sentence));
        });
      }
    }
  });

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

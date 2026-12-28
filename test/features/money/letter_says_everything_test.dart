// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The standard letter against the shipped bands: whatever fact the quick view of a document names, the letter that
// is printed names too. The quick view draws the bands and the printer draws the letter, so a fact missing on one of
// the two is seen by nobody until a customer asks for it.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

/// The names a letter may leave out although the bands use them, each with its reason.
const _notInTheLetter = {
  'client_name': 'the address window prints the recipient',
  'client_address': 'the address window prints the recipient',
  'member': 'the address window prints the recipient',
  'coa_chart_name': 'only the chart of accounts fills it',
  'coa_chart_code': 'only the chart of accounts fills it',
  'country': 'only the chart of accounts fills it',
  'site_address': 'the letterhead names the site beside the address of the business',
  'vat_period': 'only the VAT report fills it',
  'vat_basis_note': 'only the VAT report fills it',
};

/// What only the status report fills; the shipped header asks for it in every document it stands on.
const _onlyInTheStatus = {'status_from', 'status_to'};

/// What each trading document says besides its lines and totals: the value of each name in the data of the test.
const _facts = {
  'quote': ['issued', 'valid_until', 'purchase_order', 'buyer_reference', 'delivery_term', 'note', 'payment_terms'],
  'order': [
    'ordered', 'wanted', 'shipped', 'purchase_order', 'origin_quote', 'order_discount', 'handover', 'ship_to', 'delivery_term', //
    'note', 'payment_terms',
  ],
  'delivery_note': ['delivered', 'source', 'ship_to', 'carrier', 'tracking_code'],
  'purchase_order': ['issued', 'expected_on', 'note'],
};

/// Words of the template language that are no names.
const _words = {
  'if', 'elsif', 'else', 'endif', 'for', 'endfor', 'in', 'and', 'or', 'not', 'nil', 'true', 'false', 'contains', //
};

/// Every name [template] reads from its data. A field of a row is told with its list (`lines.amount`), whatever the
/// template calls the row, so two templates that name their rows differently can be compared.
Set<String> _namesIn(String template) {
  final rows = {
    for (final m in RegExp(r'\{%-?\s*for\s+(\w+)\s+in\s+(\w+)').allMatches(template)) m[1]!: m[2]!,
  };
  final names = <String>{...rows.values};
  for (final tag in RegExp(r'\{\{(.*?)\}\}|\{%(.*?)%\}').allMatches(template)) {
    final code = (tag[1] ?? tag[2]!).replaceAll(RegExp('"[^"]*"|&quot;.*?&quot;'), '');
    for (final m in RegExp(r'[a-z_][\w.]*').allMatches(code)) {
      final parts = m[0]!.split('.');
      if (_words.contains(parts.first)) continue;
      final list = rows[parts.first];
      if (list == null) {
        names.add(m[0]!);
      } else if (parts.length > 1) {
        names.add('$list.${parts.skip(1).join('.')}');
      }
    }
  }
  return names;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  /// The letter the app prints for [kindId] when the business designed nothing.
  String letterOf(String kindId) => resolveLayoutXmlFor(
        template: InvoicePdfTemplate.empty,
        kindId: kindId,
        letterStandard: true,
        l10n: l10n,
      )!;

  for (final kind in reportKinds(reminderLevels: 2).where((k) => isPersonFacingKind(k.id))) {
    test('the letter of ${kind.id} names every fact of its quick view', () {
      final bands = defaultBandsForDoc(kind.id, l10n);
      final shown = _namesIn('${bands.header}\n${bands.body}\n${bands.footer}\n${bands.continuation}');
      final printed = _namesIn(letterOf(kind.id));
      final allowed = {..._notInTheLetter.keys, if (kind.id != 'status') ..._onlyInTheStatus};
      expect(shown.difference(printed).difference(allowed), isEmpty);
    });
  }

  for (final MapEntry(key: kindId, value: facts) in _facts.entries) {
    testWidgets('the printed $kindId says its dates, its references and its addresses', (tester) async {
      final text = await tester.runAsync(() async {
        // each fact prints its own name in capitals, so a missing one is told by name
        final data = <String, Object?>{
          for (final fact in _facts.values.expand((f) => f)) fact: fact.replaceAll('_', '').toUpperCase(),
          'workspace': 'Coworking',
          'number': 'REF-1',
          'lines': [
            {
              'no': '1', 'label': 'Chair', 'qty': '2', 'unit_price': '10', 'amount': '20', 'left': '0', //
              'wanted': 'LINEWANTED', 'shipped': 'LINESHIPPED', 'your_article': 'LINECODE',
            },
          ],
          'vat': <Object?>[],
          'has_vat': false,
          'net_total': '20',
          'total': '20',
        };
        final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
        final bytes = await buildLayoutPdf(
          document: renderLayoutDocument(letterOf(kindId), data),
          data: data,
          documentTitle: kindId,
          pageLabel: 'Page',
          baseFont: font,
          boldFont: font,
        );
        return pdfPageLines(Uint8List.fromList(bytes)).join(' ');
      });
      final wanted = [
        for (final fact in facts) fact.replaceAll('_', '').toUpperCase(),
        if (kindId == 'order') ...['LINEWANTED', 'LINESHIPPED'],
        if (kindId == 'order' || kindId == 'delivery_note') 'LINECODE',
      ];
      expect(wanted.where((fact) => !text!.contains(fact)), isEmpty);
    });
  }
}

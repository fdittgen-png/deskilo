// PROBE: what a quote, an order, a delivery note and a purchase order say when the app prints them with the standard
// letter, against the letter's own body (which the command line prints).
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('trading letters', () async {
    final base = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    final data = <String, Object?>{
      'workspace': 'Demo & Co', 'workspace_address': 'Street 1, 12345 Town', 'client_name': 'Customer A', 'client_address': 'Street 2\n54321 Town',
      'number': 'REF-0001', 'issued': 'ISSUEDDATE', 'valid_until': 'VALIDUNTIL', 'issued_by': 'ISSUER', 'purchase_order': 'CUSTOMERORDER', 'buyer_reference': 'BUYERREF',
      'ordered': 'ORDEREDDATE', 'wanted': 'WANTEDDATE', 'shipped': 'SHIPDATE', 'origin_quote': 'FROMQUOTE', 'order_discount': 'DISCOUNT', 'handover': 'HANDOVER', 'ship_to': 'SHIPTO',
      'delivered': 'DELIVEREDDATE', 'source': 'SOURCEDOC', 'carrier': 'CARRIER', 'tracking_code': 'TRACKING', 'expected_on': 'EXPECTEDDATE',
      'lines': [for (var i = 1; i < 4; i++) {'no': '$i', 'label': 'Line $i', 'qty': '1', 'unit_price': '10', 'amount': '10', 'left': '0', 'wanted': '', 'shipped': ''}],
      'net_total': '30', 'vat_total': '6', 'has_vat': true, 'vat': [{'rate': '20 %', 'net': '30', 'amount': '6'}], 'total': '36', 'note': 'NOTE',
      'payment_terms': 'TERMS', 'escompte': '', 'late_penalty': '', 'recovery_indemnity': '',
    };
    final facts = {
      'quote': ['ISSUEDDATE', 'VALIDUNTIL', 'CUSTOMERORDER', 'BUYERREF', 'NOTE', 'TERMS'],
      'order': ['ORDEREDDATE', 'WANTEDDATE', 'SHIPDATE', 'CUSTOMERORDER', 'FROMQUOTE', 'DISCOUNT', 'HANDOVER', 'SHIPTO', 'NOTE', 'TERMS'],
      'delivery_note': ['DELIVEREDDATE', 'SOURCEDOC', 'CUSTOMERORDER', 'SHIPTO', 'CARRIER', 'TRACKING'],
      'purchase_order': ['ISSUEDDATE', 'EXPECTEDDATE', 'NOTE'],
    };
    for (final MapEntry(key: kind, value: wanted) in facts.entries) {
      Future<String> text(String xml) async => pdfPageLines(Uint8List.fromList(await buildLayoutPdf(
            document: renderLayoutDocument(xml, data), data: data, documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold))).join(' ');
      final app = await text(resolveLayoutXmlFor(template: InvoicePdfTemplate.empty, kindId: kind, letterStandard: true, l10n: AppLocalizationsEn())!);
      final own = await text(defaultLetterLayoutXml(kind, const LetterStrings()));
      // ignore: avoid_print
      print('TRADE $kind: the app prints ${wanted.where(app.contains).toList()}, not ${wanted.where((w) => !app.contains(w)).toList()}; the letter\'s own body lacks ${wanted.where((w) => !own.contains(w)).toList()}');
      // ignore: avoid_print
      print('TRADE   words of the app: ${app.length > 420 ? app.substring(0, 420) : app}');
    }
  });
}

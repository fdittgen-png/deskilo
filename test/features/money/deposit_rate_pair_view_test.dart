// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A final invoice after a change of the VAT rate, before it is issued and on its page: what is sold, the two lines that
// keep the rate of the paid part, the deposit taken off and the amount to pay, one under the other, at every width.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/documents/deposit_wording.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_parts.dart';
import 'package:deskilo/features/money/presentation/standalone/previewed_document_card.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';
import '../../helpers/pump_app.dart';

/// 1,000.00 without VAT sold at 12 % after a deposit of 110.00 paid at 10 %, worded in [language].
Invoice _invoice(String language) {
  const part = (rate: 10, net: 10000, tax: 1000);
  final paidOn = DateTime(2026, 11, 27);
  String label(DepositRole role) => depositRateLabel(role, paidOn, 10, language: language);
  Map<String, Object?> role(DepositRole role) => {...deductedPart, 'role': role.wire};
  return depositDocument('final-1', 'INV-2026-0002', [
    depositLine('goods-0', language == 'de' ? 'Eichentisch' : 'Oak table', (rate: 12, net: 100000, tax: 12000)),
    depositLine('off-0', label(DepositRole.rateOff), (rate: 12, net: -10000, tax: -1200), deposit: role(DepositRole.rateOff)),
    depositLine('paid-0', label(DepositRole.ratePaid), part, deposit: role(DepositRole.ratePaid)),
    depositLine(
      'deducted-0',
      depositDeductionLabel('INV-2026-0001', language: language, arrhes: false),
      negated(part),
      deposit: deductedPart,
    ),
  ]);
}

/// What the check before the issue and the page of the issued invoice show of [invoice].
Widget _page(Invoice invoice) => Scaffold(
  body: SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        PreviewedDocumentCard(
          preview: PreviewedDocument(
            missing: const [],
            lines: invoice.lines,
            totalCents: invoice.totalCents,
            currency: invoice.currency,
            vatTotals: invoice.vatTotals,
          ),
        ),
        InvoiceLinesCard(invoice: invoice),
      ],
    ),
  ),
);

void main() {
  for (final (language, said, amounts, total) in const [
    (
      'en',
      [
        'Oak table',
        "Part paid in advance on 27/11/2026, at today's rate",
        'Part paid in advance on 27/11/2026, at 10% VAT',
        'Less deposit invoice no. INV-2026-0001',
      ],
      ['1,120.00', '112.00', '110.00', '110.00'],
      '1,008.00',
    ),
    (
      'de',
      [
        'Eichentisch',
        'Am 27.11.2026 vorausbezahlter Teil, zum heutigen Steuersatz',
        'Am 27.11.2026 vorausbezahlter Teil, mit 10 % USt.',
        'Abzüglich Anzahlungsrechnung Nr. INV-2026-0001',
      ],
      ['1.120,00', '112,00', '110,00', '110,00'],
      '1.008,00',
    ),
  ]) {
    for (final width in const [390.0, 768.0, 1440.0]) {
      testWidgets('sold, the pair, the deposit, in this order ($language, $width)', (tester) async {
        final invoice = _invoice(language);
        await pumpApp(
          tester,
          _page(invoice),
          size: Size(width, 1000),
          locale: Locale(language),
          theme: DeskiloTheme.light(),
          overrides: [
            appFormatProvider.overrideWithValue(AppFormat(locale: language == 'de' ? 'de_DE' : 'en_GB', currencyCode: 'EUR')),
          ],
        );
        await tester.pumpAndSettle();
        for (final card in [PreviewedDocumentCard, InvoiceLinesCard]) {
          final inCard = find.byType(card);
          final tops = [
            for (final words in said)
              tester.getTopLeft(find.descendant(of: inCard, matching: find.textContaining(words))).dy,
          ];
          expect(tops, [...tops]..sort(), reason: '$card');
          expect(tops.toSet().length, 4);
        }
        // the check adds the tax below its lines and says what is left to pay; the page shows each line with its tax
        final due = find.descendant(of: find.byType(PreviewedDocumentCard), matching: find.textContaining(total));
        final last = find.descendant(of: find.byType(PreviewedDocumentCard), matching: find.textContaining(said.last));
        expect(tester.getTopLeft(due).dy, greaterThan(tester.getBottomLeft(last).dy));
        for (final amount in amounts.toSet()) {
          expect(
            find.descendant(of: find.byType(InvoiceLinesCard), matching: find.textContaining(amount)),
            findsNWidgets(amounts.where((a) => a == amount).length),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The folded part of an invoice's page that names the tax rules it was issued
// under, on the phone and at the desk, and its absence.
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sections.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/frozen_tax_rules.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

/// Shows the amounts of [invoice] as its page does, in a window of [size].
Future<void> _pumpAmounts(WidgetTester tester, Invoice invoice, Size size) async {
  final sections = InvoiceDetailSections(
    invoice: invoice,
    canIssue: true,
    isEu: false,
    reminder: null,
    replacedByNumber: '',
    transmission: null,
    journey: null,
  );
  await pumpStateScreen(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => ListView(children: sections.amounts(context, association: false)),
      ),
    ),
    overrides: standardTestOverrides(),
    size: size,
  );
  await tester.pump();
}

/// Opens the folded part.
Future<void> _unfold(WidgetTester tester) async {
  await tester.tap(find.text(AppLocalizationsEn().invoiceTaxRulesTitle));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

String? _line(WidgetTester tester, int i) => tester.widget<Text>(find.byKey(ValueKey('invoice-tax-rule-$i'))).data;

void main() {
  for (final (name, size) in [('phone (390)', const Size(390, 844)), ('desk (1440)', const Size(1440, 900))]) {
    group(name, () {
      testWidgets('an invoice folds the rules away and says them when opened', (tester) async {
        await _pumpAmounts(tester, taxRuledInvoice(invoiceTaxRules), size);
        expect(find.byKey(const ValueKey('invoice-tax-rule-0')), findsNothing);
        await _unfold(tester);
        expect(_line(tester, 0), startsWith('Invoicing rules for Canada, first version, read on '));
        expect(_line(tester, 1), startsWith('Rate 14.975% for Canada, version from '));
        expect(_line(tester, 1), isNot(contains('corrected invoice')));
        expect(find.byKey(const ValueKey('invoice-tax-rule-2')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a credit note says the day is that of the invoice it corrects', (tester) async {
        await _pumpAmounts(tester, taxRuledInvoice(creditTaxRules, creditOf: 'invoice-1'), size);
        await _unfold(tester);
        expect(_line(tester, 0), endsWith(', the tax point of the corrected invoice'));
        expect(find.byKey(const ValueKey('invoice-tax-rule-1')), findsNothing);
      });

      for (final (what, rules) in [('an older document', null), ('a malformed key', 'x')]) {
        testWidgets('$what has no such part', (tester) async {
          await _pumpAmounts(tester, taxRuledInvoice(rules), size);
          expect(find.byKey(const ValueKey('invoice-detail-total')), findsOneWidget);
          expect(find.byKey(const ValueKey('invoice-tax-rules')), findsNothing);
        });
      }
    });
  }
}

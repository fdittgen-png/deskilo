// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules of a legal snapshot: what is read of them, and what the
// invoice's own page says.
import 'package:deskilo/features/money/domain/invoice_tax_rules.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sections.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/frozen_tax_rules.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

/// The rules read of a snapshot holding [taxRules], in words a failure shows.
List<String> _read(Object? taxRules) => [
  for (final rule in frozenTaxRulesOf({'tax_rules': taxRules}))
    [
      switch (rule) {
        FrozenIssuingRule() => 'issuing',
        FrozenRateRule(:final percent) => 'rate $percent',
      },
      rule.country,
      rule.validFrom.toIso8601String().substring(0, 10),
      rule.readOn.toIso8601String().substring(0, 10),
    ].join(' '),
];

/// The snapshot's rules with their component part replaced.
Map<String, Object?> _components(Object? value) => {...invoiceTaxRules, 'components': value};

/// Shows the amounts of [invoice] as its page does.
Future<void> _pumpAmounts(WidgetTester tester, Invoice invoice) async {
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
  );
  await tester.pump();
}

String? _line(WidgetTester tester, int i) => tester.widget<Text>(find.byKey(ValueKey('invoice-tax-rule-$i'))).data;

void main() {
  final en = AppLocalizationsEn();

  group('reading the snapshot', () {
    test('an invoice names its issuing rule, then the rule of each rate', () {
      expect(_read(invoiceTaxRules), [
        'issuing CA 1900-01-01 2026-08-04',
        'rate 14.975 CA 2026-03-01 2026-07-31',
      ]);
    });

    test('a credit note names no issuing rule', () {
      expect(_read(creditTaxRules), ['rate 14.975 CA 2026-03-01 2026-07-31']);
    });

    test('a document without the key names none', () {
      expect(frozenTaxRulesOf(null), isEmpty);
      expect(frozenTaxRulesOf(const {'schema': 1}), isEmpty);
    });

    test('whatever the key holds, only whole rules are read and nothing fails', () {
      for (final odd in <Object?>[null, 'x', 7, const <Object?>[], const <Object?, Object?>{}, const {'gate': 'x', 'components': 3}]) {
        expect(_read(odd), isEmpty, reason: '$odd');
      }
      const issuing = 'issuing CA 1900-01-01 2026-08-04';
      expect(_read(_components(const {'on': '2026-07-31', 'rules': 'x'})), [issuing]);
      expect(_read(_components({'on': '2026-02-30', 'rules': [taxRuleRow('CA', '5', '2026-01-01', percent: 5)]})), [issuing]);
      expect(
        _read(_components({
          'on': '2026-07-31',
          'rules': [
            null,
            'x',
            taxRuleRow('CA', 'no rate', '2026-01-01'),
            taxRuleRow(' ', 'no country', '2026-01-01', percent: 5),
            taxRuleRow('CA', 'no day', 'soon', percent: 5),
            {...taxRuleRow('ca', '5', '2026-01-01'), 'percent': '5', 'unknown': true},
          ],
        })),
        [issuing, 'rate 5.0 CA 2026-01-01 2026-07-31'],
      );
    });
  });

  group('the page of the document', () {
    testWidgets('an invoice says which rules applied, their version and the day', (tester) async {
      await _pumpAmounts(tester, taxRuledInvoice(invoiceTaxRules));
      expect(find.text(en.invoiceTaxRulesTitle), findsOneWidget);
      // The first version has no day of its own to state: 1900 is where the
      // reference opens, not when the law began.
      expect(_line(tester, 0), startsWith('Rules for issuing invoices (Canada): first version, read on '));
      expect(_line(tester, 0), isNot(contains('1900')));
      expect(_line(tester, 1), startsWith('Breakdown of the 14.975% tax rate (Canada): version from '));
      expect(_line(tester, 1), allOf(contains('2026'), isNot(contains('corrected invoice'))));
      expect(find.byKey(const ValueKey('invoice-tax-rule-2')), findsNothing);
    });

    testWidgets('a credit note says the day is that of the invoice it corrects', (tester) async {
      await _pumpAmounts(tester, taxRuledInvoice(creditTaxRules, creditOf: 'invoice-1'));
      expect(_line(tester, 0), startsWith('Breakdown of the 14.975% tax rate (Canada): version from '));
      expect(_line(tester, 0), endsWith(', the tax point of the corrected invoice'));
      expect(find.byKey(const ValueKey('invoice-tax-rule-1')), findsNothing);
    });

    for (final (name, rules) in [('an older document', null), ('a malformed key', 'x')]) {
      testWidgets('$name shows nothing new', (tester) async {
        await _pumpAmounts(tester, taxRuledInvoice(rules));
        expect(find.byKey(const ValueKey('invoice-detail-total')), findsOneWidget);
        expect(find.byKey(const ValueKey('invoice-tax-rules')), findsNothing);
      });
    }
  });
}

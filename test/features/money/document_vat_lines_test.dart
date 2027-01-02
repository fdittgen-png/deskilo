// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What VAT is in a total: the net, each rate's VAT, or that there is none and why, read from the frozen totals.
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/quotes/document_vat_lines.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

/// The totals as the server freezes them, each group as (percent, category, net, vat).
QuoteTotals _totals(List<(num, String, int, int)> groups) => QuoteTotals.fromJson(
  JsonReader.of({
    'total_cents': groups.fold<int>(0, (s, g) => s + g.$3 + g.$4),
    'currency': 'EUR',
    'vat_totals': [
      for (final (percent, category, net, vat) in groups)
        {'percent': percent, 'category': category, 'net_cents': net, 'vat_cents': vat, 'gross_cents': net + vat},
    ],
  }, context: 'totals'),
);

/// The lines shown under [totals] by a business that charges VAT today.
Future<List<String>> _shown(WidgetTester tester, QuoteTotals totals) async {
  await pumpApp(
    tester,
    Scaffold(body: DocumentVatLines(totals: totals)),
    overrides: replacingOverrides(standardTestOverrides(), [businessNoVatProvider.overrideWithValue(null)]),
  );
  await tester.pumpAndSettle();
  return [
    for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(DocumentVatLines), matching: find.byType(Text)))) t.data!,
  ];
}

void main() {
  final en = AppLocalizationsEn();

  testWidgets('a quote at 20 % says its net and its VAT', (tester) async {
    final lines = await _shown(tester, _totals([(20, 'S', 45000, 9000)]));
    expect(lines, hasLength(2));
    expect(lines.first, contains('450.00'));
    expect(lines.last, allOf(contains('20'), contains('90.00')));
  });

  testWidgets('one of the time before the business charged VAT says so, the net being the total', (tester) async {
    final lines = await _shown(tester, _totals([(0, 'O', 54000, 0)]));
    expect(lines.first, contains('540.00'));
    expect(lines.last, en.documentNoVatLine(en.documentNoVatNotSubject));
  });

  testWidgets('one with reverse charge says so', (tester) async {
    final lines = await _shown(tester, _totals([(0, 'AE', 54000, 0)]));
    expect(lines.last, en.documentNoVatLine(en.documentNoVatReverseCharge));
  });

  testWidgets('totals without a VAT breakdown say nothing', (tester) async {
    expect(await _shown(tester, const QuoteTotals(totalCents: 100, currency: 'EUR')), isEmpty);
  });
}

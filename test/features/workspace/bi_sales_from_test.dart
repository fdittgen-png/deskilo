// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which sales a money figure of the analysis holds: said beside the figure, beside its estimates, and only as far as the
// server counted them.
import 'package:deskilo/features/workspace/domain/bi_analysis.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_dashboard_content.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/bi_purchase_reader.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _contribution = 'finance.recorded_contribution';
const _after = 'finance.contribution_after_depreciation';

/// The answer of a server for March 2026; [till] is the field a server that counts the till adds.
CostSummaryKpi _answer({
  String? sales = '2000',
  String? left = '900',
  String? after = '880',
  Map<String, Object?> till = const {},
  List<String> reasons = const [],
}) => costSummaryFromJson({
  'from': '2026-03', 'to': '2026-03', 'currency': 'EUR',
  'operating_costs_minor': '1100', 'acquisitions_minor': '0', 'net_sales_minor': sales, 'contribution_minor': left,
  'unresolved_lines': 0, 'unqualified_lines': 0, 'book_depreciation_minor': '20', 'after_depreciation_minor': after,
  'unbilled_minor': null, 'unbilled_overdue_minor': null, 'unbilled_upcoming_minor': null, 'forecast_minor': null,
  'quality': const <String>[], 'reasons': reasons, 'computed_at': '2026-03-20T10:00:00Z',
  ...till,
});

/// What the dashboard and its printed page say of [moduleId] on 20 March, after four finished months.
BiDashboardContent _content(String moduleId, BiMeasure measure) {
  const march = BiPeriod(BiGrain.month, 2026, 3);
  return biDashboardContent(
    module: biModules.firstWhere((m) => m.id == moduleId),
    view: biModuleViews[moduleId]!,
    result: BiResult(
      period: march,
      total: BiRow(key: BiRow.totalKey, label: null, current: measure),
      computedAt: DateTime.utc(2026, 3, 20),
      currency: 'EUR',
    ),
    series: BiSeries([
      for (var back = 4; back > 0; back--) BiSeriesPoint(period: march.shift(-back), value: 1000 + back),
      const BiSeriesPoint(period: march, value: 900, standing: BiStanding.running),
    ]),
    extras: const BiDashboardExtras(),
    l10n: AppLocalizationsEn(),
    locale: 'en',
    from: DateTime.utc(2026, 3),
    to: DateTime.utc(2026, 4),
    now: DateTime.utc(2026, 3, 20),
  );
}

void main() {
  setUpAll(initializeDateFormatting);

  final l10n = AppLocalizationsEn();
  const both = {'till_net_sales_minor': '500'};

  test('an answer with the till says its part; one without it claims nothing', () {
    final counted = _answer(till: both);
    expect(counted.tillCounted, isTrue);
    expect(counted.tillNetSalesMinor, 500);
    final older = _answer();
    expect(older.tillCounted, isFalse);
    expect(older.tillNetSalesMinor, isNull);
    expect(older.contributionMinor, 900);
  });

  test('both figures say which sales are in them', () {
    for (final id in [_contribution, _after]) {
      final view = biModuleViews[id]!;
      final withTill = view.counted(costMeasure(_answer(till: both), id), l10n, 'en');
      expect(withTill, contains(l10n.biSalesWithTill), reason: id);
      final older = view.counted(costMeasure(_answer(), id), l10n, 'en');
      expect(older, contains(l10n.biSalesInvoicesOnly), reason: id);
      expect(older, isNot(contains(l10n.biSalesWithTill)), reason: id);
    }
    final costs = biModuleViews['purchases.operating_costs']!.counted(costMeasure(_answer(till: both), 'purchases.operating_costs'), l10n, 'en');
    expect(costs, isNot(contains(l10n.biSalesWithTill)), reason: 'the costs hold no sale');
  });

  test('a receipt that cannot be counted: no figure, the reason in words, and the costs stay', () {
    for (final (reason, words) in [
      ('till_currency_mix', l10n.biSalesTillCurrency),
      ('till_lines_missing', l10n.biSalesTillLines),
    ]) {
      final k = _answer(sales: null, left: null, after: null, till: const {'till_net_sales_minor': null}, reasons: [reason]);
      for (final id in [_contribution, _after]) {
        final m = costMeasure(k, id);
        expect(m.unknown, isTrue, reason: id);
        expect(biModuleViews[id]!.note(m, l10n, 'en'), words, reason: id);
      }
      final costs = costMeasure(k, 'purchases.operating_costs');
      expect(costs.unknown, isFalse);
      expect(costs.numerator, 1100);
      expect(biModuleViews['purchases.operating_costs']!.note(costs, l10n, 'en'), isNot(words));
    }
  });

  test('sales that are empty without a till are an answer that did not travel', () {
    final k = _answer(sales: null);
    expect(costMeasure(k, 'purchases.operating_costs').unknown, isTrue);
    expect(k.reasons, contains('amount_not_exact'));
    expect(_answer(till: const {'till_net_sales_minor': 0.5}).reasons, contains('amount_not_exact'));
  });

  test('an estimate says which sales it is drawn from, on the page and on paper', () {
    final invoiced = _content('finance.invoiced', const BiMeasure(numerator: 900));
    expect(invoiced.runRate, endsWith(l10n.biEstimateInvoicesOnly('')));
    expect(invoiced.projectionBasis, endsWith(l10n.biEstimateInvoicesOnly('')));
    final sold = _content(_contribution, costMeasure(_answer(till: both), _contribution));
    expect(sold.runRate, endsWith(l10n.biEstimateWithTill('')));
    expect(sold.projectionBasis, endsWith(l10n.biEstimateWithTill('')));
    final older = _content(_contribution, costMeasure(_answer(), _contribution));
    expect(older.runRate, endsWith(l10n.biEstimateInvoicesOnly('')));
    final costs = _content('purchases.operating_costs', costMeasure(_answer(till: both), 'purchases.operating_costs'));
    expect(costs.runRate, isNotNull);
    expect(costs.runRate, isNot(contains('rawn from')));
    expect(costs.projectionBasis, isNot(contains('rawn from')));
  });
}

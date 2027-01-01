// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5278 (split from #4935) -- the desk Overview compares each figure with the
// month before, on the tile itself:
//   * two currencies: each figure compares within its own currency (the
//     invoiced figure in CHF, the purchases in EUR), and a month booked in
//     another currency than this one compares nothing;
//   * a gap: a month the server could not answer shows no change, never a
//     drop to zero (the rule itself: bi_analysis_test, "a month without a
//     figure before it compares nothing: a gap is never a zero");
//   * a reader without the analytics right sees no figure, no comparison and
//     no error, and nothing is asked of the server;
//   * the light, dark and warm themes at 390, 1024 and 1440: the arrow and its
//     words are drawn, in the theme's own colour, and nothing overflows.
// The clock is the fixture's (kTestNow, mid-May 2026): May is running, April is
// over.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/dashboard_grid.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/overview_more.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/unavailable_kpi_repository.dart';

const _invoiced = 'finance.invoiced';
const _payables = 'purchases.ap_outstanding';

/// `YYYY-MM` of [d].
String _month(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// This month and the one before it, on the test clock.
final _thisMonth = _month(kTestNow);
final _lastMonth = _month(DateTime(kTestNow.year, kTestNow.month - 1));

/// One month's invoicing: its currency and amount, for a month that is over what of it was invoiced until this day and
/// whether most of it fell on a few days; or no answer at all.
typedef _Booked = ({String currency, int invoicedMinor, int? sameDaysMinor, bool onFewDays})?;

/// The invoiced and collected figures per month; a month mapped to null is
/// one the server could not answer.
class _Finance implements FinanceKpiRepository {
  _Finance(this.months);

  final Map<String, _Booked> months;
  int calls = 0;

  @override
  Future<FinanceSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    calls++;
    final booked = months[fromMonth];
    if (booked == null) throw const KpiUnavailable('no history');
    return financeSummaryFromJson({
      'from': fromMonth,
      'to': toMonth,
      'currency': booked.currency,
      'invoiced_minor': '${booked.invoicedMinor}',
      'credit_notes_minor': '0',
      'collected_minor': '${booked.invoicedMinor ~/ 2}',
      'invoices': 4,
      'matches': 2,
      'quality': const <String>[],
      'reasons': const <String>[],
      'computed_at': '2026-05-02T10:00:00Z',
      if (booked.sameDaysMinor case final days?)
        'same_days': {
          'invoiced_minor': '$days',
          'credit_notes_minor': '0',
          'collected_minor': '${days ~/ 2}',
          'few_days_invoiced_minor': '${booked.onFewDays ? booked.invoicedMinor : 0}',
          'few_days_collected_minor': '0',
        },
    });
  }
}

/// The purchases, in euros: more owed to suppliers this month than last.
class _Purchases implements PurchaseKpiRepository {
  @override
  Future<PurchaseSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async => purchaseSummaryFromJson({
    'from': fromMonth,
    'to': toMonth,
    'currency': 'EUR',
    'ap_outstanding_minor': fromMonth == _thisMonth ? '50000' : '40000',
    'member_due_minor': '7000',
    'pending_count': 2,
    'pending_minor': '5000',
    'outflows_minor': '6000',
    'outflows': 1,
    'quality': const <String>[],
    'reasons': const <String>[],
    'computed_at': '2026-05-02T10:00:00Z',
  });
}

List<Override> _overrides(
  _Finance finance, {
  Set<WorkspacePermission> rights = const {
    WorkspacePermission.viewAnalytics,
    WorkspacePermission.viewFinances,
  },
}) => [
  ...standardTestOverrides(
    workspace: FakeWorkspaceRepository.withWorkspace(),
    clock: FixedClock(kTestNow),
    financeKpis: finance,
  ),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.workspaceStatus,
    WorkspaceFeature.invoicing,
    WorkspaceFeature.purchaseAnalytics,
  }),
  myPermissionsProvider.overrideWithValue(rights),
  attentionProvider.overrideWith((ref) async => const []),
  // No seat server: the series are read one figure at a time, from the fakes.
  kpiRepositoryProvider.overrideWithValue(const UnavailableKpiRepository()),
  purchaseKpiRepositoryProvider.overrideWithValue(_Purchases()),
  costKpiRepositoryProvider.overrideWithValue(
    const UnavailableCostKpiRepository(),
  ),
  costAllocationRepositoryProvider.overrideWithValue(
    const UnavailableCostAllocationRepository(),
  ),
];

Future<void> _pump(
  WidgetTester tester,
  _Finance finance, {
  Set<WorkspacePermission>? rights,
  ThemeData? theme,
  Size size = const Size(1024, 3000),
}) async {
  const screen = WorkspaceOverviewScreen();
  await pumpApp(
    tester,
    theme == null ? screen : Theme(data: theme, child: screen),
    size: size,
    overrides: rights == null
        ? _overrides(finance)
        : _overrides(finance, rights: rights),
  );
  await tester.pumpAndSettle();
  await openMoreFigures(tester);
}

Finder _tile(String id) => find.byKey(ValueKey('overview-tile-$id'));

Finder _in(String id, Finder f) => find.descendant(of: _tile(id), matching: f);

/// The words of [id]'s comparison, or null when the tile compares nothing.
String? _change(WidgetTester tester, String id) {
  final l10n = AppLocalizationsEn();
  final said = [l10n.biChangeVsPrevious(''), l10n.biSameDaysVsPrevious(''), l10n.biLastMonthWas('')];
  final words = _in(
    id,
    find.byWidgetPredicate(
      (w) => w is Text && said.any((words) => w.data?.contains(words) ?? false),
    ),
  );
  if (words.evaluate().isEmpty) return null;
  return tester.widget<Text>(words).data;
}

/// This month in CHF; the month before in [lastCurrency] (or unanswered), half of it until this day.
_Finance _swiss({String? lastCurrency = 'CHF', int? sameDays = 50000, bool onFewDays = false}) => _Finance({
  _thisMonth: (currency: 'CHF', invoicedMinor: 60000, sameDaysMinor: null, onFewDays: false),
  _lastMonth: lastCurrency == null
      ? null
      : (currency: lastCurrency, invoicedMinor: 100000, sameDaysMinor: sameDays, onFewDays: onFewDays),
});

void main() {
  group('two currencies', () {
    testWidgets('each figure compares within its own currency', (
      tester,
    ) async {
      await _pump(tester, _swiss());
      final invoiced = _change(tester, _invoiced);
      expect(invoiced, isNotNull, reason: 'April and May are both in CHF');
      expect(invoiced, contains('CHF'));
      expect(invoiced, isNot(contains('€')));
      final payables = _change(tester, _payables);
      expect(payables, isNotNull, reason: 'the purchases compare in euros');
      expect(payables, contains('€'));
      expect(payables, isNot(contains('CHF')));
      expect(_in(_invoiced, find.byType(KpiTrendMark)), findsOneWidget);
      expect(_in(_payables, find.byType(KpiTrendMark)), findsOneWidget);
    });

    testWidgets('a month in another currency compares nothing, and the '
        'figure of this month still stands', (tester) async {
      await _pump(tester, _swiss(lastCurrency: 'EUR'));
      expect(
        _change(tester, _invoiced),
        isNull,
        reason: 'euros are never compared with francs, nor converted',
      );
      expect(_in(_invoiced, find.byType(KpiTrendMark)), findsNothing);
      final figure = tester
          .widget<Text>(find.byKey(const ValueKey('overview-value-$_invoiced')))
          .data;
      expect(figure, contains('CHF'));
      expect(_change(tester, _payables), isNotNull);
    });
  });

  testWidgets('while the month runs it is compared with the same days of the month before', (tester) async {
    await _pump(tester, _swiss());
    // 600 francs by now, against the 500 of these days of April, whose whole was 1,000
    expect(_change(tester, _invoiced), allOf(contains('100.00'), endsWith(' vs the same days of the previous period')));
    expect(_change(tester, _payables), endsWith(' vs previous period'), reason: 'a balance does not add up day by day');
    expect(find.textContaining('At this pace'), findsNothing);
  });

  testWidgets('most of a month on a few days, or a server that does not say the days: the month before is named, without a '
      'percentage or an arrow', (tester) async {
    for (final finance in [_swiss(sameDays: 0, onFewDays: true), _swiss(sameDays: null)]) {
      await _pump(tester, finance);
      expect(_change(tester, _invoiced), matches(RegExp(r'^Last month CHF.?1,000\.00$')));
      expect(_in(_invoiced, find.textContaining('%')), findsNothing);
      expect(_in(_invoiced, find.byType(KpiTrendMark)), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a month the server could not answer shows no change, never a '
      'drop to zero', (tester) async {
    final finance = _swiss(lastCurrency: null);
    await _pump(tester, finance);
    expect(finance.calls, greaterThan(0), reason: 'the figures were read');
    expect(_change(tester, _invoiced), isNull);
    expect(_in(_invoiced, find.byType(KpiTrendMark)), findsNothing);
    expect(_in(_invoiced, find.textContaining('100.0%')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('overview-value-$_invoiced')))
          .data,
      contains('CHF'),
      reason: 'the month that is known keeps its figure',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reader without the analytics right sees no comparison and '
      'no error', (tester) async {
    final finance = _swiss();
    await _pump(
      tester,
      finance,
      rights: const {WorkspacePermission.viewFinances},
    );
    expect(_tile(_invoiced), findsNothing);
    expect(_tile(_payables), findsNothing);
    expect(find.byType(KpiTrendMark), findsNothing);
    expect(
      find.textContaining(AppLocalizationsEn().biChangeVsPrevious('')),
      findsNothing,
    );
    expect(find.text(AppLocalizationsEn().overviewUnavailable), findsNothing);
    expect(finance.calls, 0, reason: 'nothing is asked that may not be read');
    expect(tester.takeException(), isNull);
  });

  group('themes and widths', () {
    final themes = {
      'light': DeskiloTheme.light(animations: false),
      'dark': DeskiloTheme.dark(animations: false),
      'warm': DeskiloTheme.warm(animations: false),
    };
    const sizes = [Size(390, 844), Size(1024, 1366), Size(1440, 900)];
    for (final MapEntry(key: name, value: theme) in themes.entries) {
      for (final size in sizes) {
        testWidgets('$name at ${size.width.toInt()}: the comparison is drawn '
            'in the theme and nothing overflows', (tester) async {
          await _pump(tester, _swiss(), theme: theme, size: size);
          expect(tester.takeException(), isNull);
          expect(_change(tester, _invoiced), contains('CHF'));
          final mark = _in(_invoiced, find.byType(KpiTrendMark));
          expect(mark, findsOneWidget);
          final arrow = tester.widget<Icon>(
            find.descendant(of: mark, matching: find.byType(Icon)),
          );
          expect(arrow.color, theme.colorScheme.onSurfaceVariant);
          final said = tester.widget<Semantics>(
            find.descendant(of: mark, matching: find.byType(Semantics)).first,
          );
          expect(
            said.properties.label,
            AppLocalizationsEn().dashboardTrendUp,
            reason: 'May heads past April: said in words, never by colour alone',
          );
        });
      }
    }
  });
}

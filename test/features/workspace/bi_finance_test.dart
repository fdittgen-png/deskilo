// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1924 — the first finance KPIs on the Web-BI host: invoiced and
// collected, read once from the server (the money report's predicates),
// exact to the minor unit across the JSON boundary, never a default
// currency, never a missing amount read as 0, never labelled a profit;
// compared through the shared toolbar, opened at its rows, and
// absent for a reader without the finance right.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/presentation/screens/invoice_register_screen.dart';
import 'package:deskilo/features/workspace/data/supabase_kpi_repository.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/unavailable_kpi_repository.dart';

Map<String, dynamic> _row({
  String from = '2026-03',
  String to = '2026-03',
  Object? invoiced = '123456',
  Object? credit = '15000',
  Object? collected = '98765',
  Object? currency = 'EUR',
  List<String> quality = const [],
  List<String> reasons = const [],
}) => {
  'from': from,
  'to': to,
  'currency': currency,
  'invoiced_minor': invoiced,
  'credit_notes_minor': credit,
  'collected_minor': collected,
  'invoices': 12,
  'matches': 8,
  'quality': quality,
  'reasons': reasons,
  'last_change_at': '2026-03-14T09:00:00Z',
  'computed_at': '2026-03-15T10:00:00Z',
};

/// March 2026: invoiced 1 234,56 and 150,00 of it credited, collected 987,65; February: invoiced
/// 1 000,00 and 150,00 of it credited, collected 0 (measured).
class _Finance implements FinanceKpiRepository {
  final calls = <(String, String)>[];
  String comparedCurrency = 'EUR';

  /// The fields a server with a till in its figures adds.
  Map<String, Object?> till = const {};
  Exception? failure;

  @override
  Future<FinanceSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    calls.add((fromMonth, toMonth));
    if (failure case final f?) throw f;
    return financeSummaryFromJson(
      fromMonth == '2026-02'
          ? _row(
              from: fromMonth,
              to: toMonth,
              invoiced: '100000',
              collected: '0',
              currency: comparedCurrency,
            )
          : {..._row(from: fromMonth, to: toMonth), ...till},
    );
  }
}

Future<_Finance> _pump(
  WidgetTester tester, {
  Set<WorkspacePermission>? permissions,
  bool capacity = false,
  ValueNotifier<Set<WorkspacePermission>>? live,
  Map<String, Object?> till = const {},
}) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final finance = _Finance()..till = till;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {
              'invoicing': true,
              'workspaceStatus': true,
              'capacityKpi': capacity,
            },
          ),
          clock: FixedClock(DateTime(2026, 3, 15, 12)),
          financeKpis: finance,
        ),
        platformIsWebProvider.overrideWithValue(true),
        webShellProvider.overrideWithValue(true),
        kpiRepositoryProvider.overrideWithValue(
          const UnavailableKpiRepository(),
        ),
        if (permissions != null)
          myPermissionsProvider.overrideWithValue(permissions),
        if (live != null)
          myPermissionsProvider.overrideWith((ref) {
            void changed() => ref.invalidateSelf();
            live.addListener(changed);
            ref.onDispose(() => live.removeListener(changed));
            return live.value;
          }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return finance;
}

/// These tests are about the TABLE and chart renderings of the rows; the
/// dashboard is the default view now, so they ask for the table.
String _tableView(String location) =>
    location.contains('view=')
        ? location
        : '$location${location.contains('?') ? '&' : '?'}view=table';

Future<void> _open(WidgetTester tester, String location) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(_tableView(location)),
  );
  await tester.pumpAndSettle();
}

Map<String, String> _query(WidgetTester tester) =>
    GoRouterState.of(tester.element(find.byKey(const ValueKey('bi-page'))))
        .uri
        .queryParameters;

String _in(WidgetTester tester, String module, String key) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('bi-module-$module')),
        matching: find.byKey(ValueKey(key)),
      ),
    )
    .data!;

void main() {
  group('the contract', () {
    test('unknown finance quality never becomes a qualified amount', () {
      final k = financeSummaryFromJson(_row(quality: ['future_quality']));
      expect(k.quality, contains(KpiQuality.unavailable));
    });

    test('missing finance evidence and fractional counts are refused', () {
      expect(
        () => financeSummaryFromJson(_row()..remove('quality')),
        throwsFormatException,
      );
      expect(
        () => financeSummaryFromJson(_row()..['matches'] = 1.5),
        throwsFormatException,
      );
    });

    test('amounts are exact to 2^53 − 1 and refused beyond, never rounded', () {
      expect(exactMinor('9007199254740991'), 9007199254740991);
      expect(exactMinor('-9007199254740991'), -9007199254740991);
      expect(exactMinor('9007199254740992'), isNull);
      expect(exactMinor('12.5'), isNull);
      expect(exactMinor(null), isNull);
      final big = financeSummaryFromJson(_row(invoiced: '9007199254740992'));
      expect(big.invoicedMinor, isNull);
      expect(big.quality, contains(KpiQuality.unavailable));
      expect(big.reasons, contains('amount_not_exact'));
    });

    test('a missing amount or currency is unavailable, not zero, not euro', () {
      final missing = financeSummaryFromJson(_row(collected: null));
      expect(missing.collectedMinor, isNull);
      expect(
        financeMeasure(missing, 'finance.collected').value(KpiAggregation.sum),
        isNull,
      );
      final noCurrency = financeSummaryFromJson(_row(currency: null));
      expect(noCurrency.currency, '');
      expect(noCurrency.quality, contains(KpiQuality.unavailable));
    });

    test('a measured zero is a known zero; a currency mix is unavailable', () {
      final zero = financeMeasure(
        financeSummaryFromJson(_row(collected: '0')),
        'finance.collected',
      );
      expect(zero.value(KpiAggregation.sum), 0);
      expect(zero.quality, contains(KpiQuality.knownZero));
      final mixed = financeMeasure(
        financeSummaryFromJson(
          _row(quality: ['unavailable'], reasons: ['currency_mix']),
        ),
        'finance.invoiced',
      );
      expect(mixed.value(KpiAggregation.sum), isNull);
      expect(mixed.quality, isNot(contains(KpiQuality.knownZero)));
    });

    test('the credit notes are taken off; a month that only took back is below zero, and nothing is invented', () {
      num? invoiced(Map<String, dynamic> row) =>
          financeMeasure(financeSummaryFromJson(row), 'finance.invoiced').value(KpiAggregation.sum);
      expect(invoiced(_row()), 108456);
      expect(invoiced(_row(invoiced: '0', credit: '1000')), -1000);
      expect(invoiced(_row(credit: null)), isNull, reason: 'one part is not known, so the amount is not');
      final even = financeMeasure(financeSummaryFromJson(_row(invoiced: '15000')), 'finance.invoiced');
      expect(even.value(KpiAggregation.sum), 0);
      expect(even.quality, {KpiQuality.knownZero});
    });

    test('a period is read as its whole months', () {
      expect(biMonths(const BiPeriod(BiGrain.month, 2026, 3)), (
        from: '2026-03',
        to: '2026-03',
      ));
      expect(biMonths(const BiPeriod(BiGrain.quarter, 2026, 4)), (
        from: '2026-10',
        to: '2026-12',
      ));
      expect(biMonths(const BiPeriod(BiGrain.year, 2025, 1)), (
        from: '2025-01',
        to: '2025-12',
      ));
    });

    test('the catalogue registers both, financial, behind viewFinances', () {
      for (final k in [invoicedKpi, collectedKpi]) {
        expect(kpiCatalogue, contains(k));
        expect(k.disclosure, KpiDisclosure.financial);
        expect(k.permissions, ['viewAnalytics', 'viewFinances']);
        expect(k.aggregation, KpiAggregation.sum);
      }
    });
  });

  testWidgets('the cards show the exact amounts, once per period, and say '
      'what they are not', (tester) async {
    final finance = await _pump(tester);
    await _open(tester, '/bi');
    expect(_in(tester, 'finance.invoiced', 'bi-value'), '€1,084.56');
    expect(_in(tester, 'finance.collected', 'bi-value'), '€987.65');
    expect(finance.calls, [
      ('2026-03', '2026-03'),
    ], reason: 'both cards read one summary');
    expect(
      find.textContaining('credit notes €150.00, taken off'),
      findsOneWidget,
      reason: 'what was taken off is named',
    );
    expect(find.textContaining('not over'), findsNothing);
    expect(
      find.textContaining('profit'),
      findsNothing,
      reason: 'only inside the explanation, which is folded',
    );
    await tester.tap(find.byKey(const ValueKey('bi-how-counted')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not a profit'), findsOneWidget);
  });

  testWidgets('the till is a line of its own under each figure, and the figures stay what they were', (tester) async {
    await _pump(
      tester,
      till: {'till_sales_minor': '82134', 'till_corrections_minor': '500', 'till_sales': 20, 'till_received_minor': '81000'},
    );
    await _open(tester, '/bi');
    expect(_in(tester, 'finance.invoiced', 'bi-value'), '€1,084.56');
    expect(_in(tester, 'finance.collected', 'bi-value'), '€987.65');
    expect(
      find.textContaining('Sales at the till, not in this figure: €821.34 from 20 sales, with corrections of €5.00 taken off'),
      findsOneWidget,
    );
    expect(find.textContaining('Received for sales at the till, not in this figure: €810.00'), findsOneWidget);
  });

  test('without a till, from an older server or with an amount too large, there is no line of the till', () {
    expect(financeSummaryFromJson(_row()).till, isNull);
    final large = financeSummaryFromJson({..._row(), 'till_sales_minor': '9007199254740992', 'till_corrections_minor': '0', 'till_received_minor': '0'});
    expect(large.till, isNull);
    expect(large.invoicedMinor, 123456, reason: 'the other figures stand');
  });

  testWidgets('different currencies suppress amounts, basis and percentage changes', (tester) async {
    final finance = await _pump(tester);
    finance.comparedCurrency = 'USD';
    await _open(tester, '/bi?cmp=previous');
    expect(_in(tester, 'finance.invoiced', 'bi-value'), '—');
    expect(_in(tester, 'finance.invoiced', 'bi-compared'),
        'February 2026: — (—)');
    expect(find.textContaining('credit notes €150.00'), findsNothing);
    expect(find.textContaining('different currencies are not added'), findsWidgets);
  });

  testWidgets('a comparison gives the difference in money and in percent; '
      'a measured zero base has no percent', (tester) async {
    await _pump(tester);
    await _open(tester, '/bi?cmp=previous');
    expect(
      _in(tester, 'finance.invoiced', 'bi-compared'),
      'February 2026: €850.00 (+€234.56 (+27.6%))',
    );
    expect(
      _in(tester, 'finance.collected', 'bi-compared'),
      'February 2026: €0.00 (+€987.65)',
    );
  });

  testWidgets('grouping is refused with its reason, not ignored', (
    tester,
  ) async {
    final finance = await _pump(tester);
    await _open(tester, '/bi?by=level');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bi-module-finance.invoiced')),
        matching: find.byKey(const ValueKey('bi-refused')),
      ),
      findsOneWidget,
    );
    expect(finance.calls, isEmpty);
  });

  testWidgets('the analyses can be chosen and ordered; the address keeps '
      'the order', (tester) async {
    await _pump(tester);
    await _open(tester, '/bi');
    await tester.tap(find.byKey(const ValueKey('bi-cards')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bi-card-finance.invoiced')));
    await tester.tap(
      find.byKey(const ValueKey('bi-card-up-finance.collected')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bi-cards-ok')));
    await tester.pumpAndSettle();
    // #3294 — the customer cards follow the two finance ones.
    expect(_query(tester)['cards']!.split(',').first, 'finance.collected');
    expect(_query(tester)['cards'], isNot(contains('finance.invoiced')));
    expect(
      find.byKey(const ValueKey('bi-module-finance.invoiced')),
      findsNothing,
    );
  });

  testWidgets('the source opens the invoice register; Back returns to the '
      'same analysis', (tester) async {
    await _pump(tester);
    await _open(tester, '/bi?cmp=year&cards=finance.invoiced');
    await tester.tap(find.byKey(const ValueKey('bi-drill')));
    await tester.pumpAndSettle();
    expect(find.byType(InvoiceRegisterScreen), findsOneWidget);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).pop();
    await tester.pumpAndSettle();
    expect(_query(tester), {'cmp': 'year', 'cards': 'finance.invoiced', 'view': 'table'});
  });

  testWidgets('without viewFinances the finance cards do not exist and '
      'nothing is read', (tester) async {
    final finance = await _pump(
      tester,
      permissions: {WorkspacePermission.viewAnalytics},
      capacity: true,
    );
    await _open(tester, '/bi?cards=finance.invoiced,capacity.seat_utilisation');
    expect(
      find.byKey(const ValueKey('bi-module-finance.invoiced')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('bi-cards-unavailable')), findsOneWidget);
    expect(finance.calls, isEmpty);
  });

  testWidgets('#2579 a right revoked while the figure is on screen: it is '
      'asked again and the refusal replaces it, nothing read before stays', (
    tester,
  ) async {
    const both = {
      WorkspacePermission.viewAnalytics,
      WorkspacePermission.viewFinances,
    };
    final live = ValueNotifier<Set<WorkspacePermission>>(both);
    addTearDown(live.dispose);
    final finance = await _pump(tester, live: live);
    await _open(tester, '/bi?cards=finance.invoiced');
    expect(_in(tester, 'finance.invoiced', 'bi-value'), '€1,084.56');
    final asked = finance.calls.length;

    // The server now refuses this reader, and the reader's rights change
    // (as a refresh of the membership delivers it).
    finance.failure = const KpiForbidden();
    live.value = {...both, WorkspacePermission.exportData};
    await tester.pumpAndSettle();
    expect(finance.calls.length, greaterThan(asked));
    expect(find.text('€1,234.56'), findsNothing);
    expect(find.byKey(const ValueKey('bi-forbidden')), findsOneWidget);
  });

  testWidgets('a server refusal and a failure are said, never shown as 0', (
    tester,
  ) async {
    final finance = await _pump(tester);
    finance.failure = const KpiForbidden();
    await _open(tester, '/bi?cards=finance.invoiced');
    expect(find.byKey(const ValueKey('bi-forbidden')), findsOneWidget);
    expect(find.text('€0.00'), findsNothing);
  });

  testWidgets('#2578 a figure the server defines otherwise is said, with '
      'no retry and no amount', (tester) async {
    final finance = await _pump(tester);
    finance.failure = const KpiIncompatible();
    await _open(tester, '/bi?cards=finance.invoiced');
    expect(find.byKey(const ValueKey('bi-incompatible')), findsOneWidget);
    expect(find.byKey(const ValueKey('bi-retry')), findsNothing);
    expect(find.text('€0.00'), findsNothing);
  });

  group('a failed read answers at once', () {
    test('a final answer is never retried', () {
      for (final e in <Object>[
        const KpiIncompatible(),
        const KpiUnavailable('no server'),
        const KpiForbidden(),
        const FormatException('bad'),
        const PostgrestException(message: 'timeout', code: '57014'),
      ]) {
        expect(kpiRetry(0, e), isNull, reason: '$e');
      }
      expect(biRetry(0, const BiRefused({})), isNull);
    });

    test('a transport failure is tried twice, quickly', () {
      final e = TimeoutException('slow');
      expect(kpiRetry(0, e), const Duration(milliseconds: 200));
      expect(kpiRetry(1, e), const Duration(milliseconds: 400));
      expect(kpiRetry(2, e), isNull);
    });

    test('an unavailable figure fails the card without the 76 s of '
        'retries it used to wait through', () async {
      final finance = _Finance()
        ..failure = const KpiUnavailable('no server in this mode');
      final container = ProviderContainer(
        overrides: [
          financeKpiRepositoryProvider.overrideWithValue(finance),
          clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 20))), realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 20))),
        ],
      );
      addTearDown(container.dispose);
      final provider = biModuleResultProvider(
        'ws-1',
        'finance.invoiced',
        const BiQueryContext(comparison: BiComparison.previousPeriod),
      );
      final sub = container.listen(provider, (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        container.read(provider.future).timeout(const Duration(seconds: 2)),
        throwsA(isA<KpiUnavailable>()),
      );
      expect(finance.calls, hasLength(2), reason: 'current and compared, once');
    });
  });
}

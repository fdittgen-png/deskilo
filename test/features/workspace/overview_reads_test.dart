// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One visit of the Overview, over a server that counts: every figure is read
// at most twice, once for this month and once for its whole series, however
// many months the business looks back over.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/dashboard_grid.dart';
import 'package:deskilo/features/workspace/data/bi_query_coordinator.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_windowed_figure.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/domain/kpi_bank.dart';
import 'package:deskilo/features/workspace/domain/kpi_customers.dart';
import 'package:deskilo/features/workspace/domain/kpi_items.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/kpi_projects.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo/features/workspace/domain/kpi_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_vendors.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/overview_more.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/unavailable_kpi_repository.dart';
import 'project_kpi_answers.dart';

/// The server function behind each figure of the overview, by module.
const _functions = {
  'capacity.seat_utilisation': 'kpi_seat_capacity',
  'finance.invoiced': 'kpi_finance_summary',
  'finance.collected': 'kpi_finance_summary',
  'purchases.ap_outstanding': 'kpi_purchases_summary',
  'purchases.member_reimbursements_due': 'kpi_purchases_summary',
  'purchases.pending_reviews': 'kpi_purchases_summary',
  'cash.recorded_outflows': 'kpi_purchases_summary',
  'purchases.operating_costs': 'kpi_costs_summary',
  'assets.acquisitions': 'kpi_costs_summary',
  'finance.recorded_contribution': 'kpi_costs_summary',
  'assets.book_depreciation': 'kpi_costs_summary',
  'finance.contribution_after_depreciation': 'kpi_costs_summary',
  'purchases.unbilled_commitments': 'kpi_costs_summary',
  'purchases.forecast_outflows': 'kpi_costs_summary',
  'finance.cost_allocation': 'kpi_cost_allocation',
  'people.active_memberships_current': 'kpi_memberships_current',
  'sales.overdue_receivables': 'kpi_overdue_receivables',
  'operations.pending_actions_current': 'kpi_pending_actions_current',
  'sessions.places_booked_ahead': 'kpi_class_places',
  'sessions.passes_ending': 'kpi_passes_ending',
  'sessions.fill_rate': 'kpi_sessions',
  'sessions.attendance': 'kpi_sessions',
  'sessions.no_shows': 'kpi_sessions',
  'sessions.late_cancellations': 'kpi_sessions',
  'sessions.waiting_length': 'kpi_sessions',
  'sessions.sales_invoiced': 'kpi_session_sales',
  'sessions.sales_received': 'kpi_session_sales',
  'sessions.value': 'kpi_session_sales',
  'sales.open_receivables': 'kpi_open_receivables',
  'sales.counter_today': 'kpi_counter_today',
  'sales.open_quotes': 'kpi_open_quotes',
  'purchases.open_payables': 'kpi_open_payables',
  'sessions.appointments_ahead': 'kpi_appointments_ahead',
  'stock.below_minimum': 'kpi_stock_below_minimum',
  'customers.payment_behaviour': 'kpi_customer_quality',
  'customers.dunning_load': 'kpi_customer_quality',
  'customers.credit_and_writeoff': 'kpi_customer_quality',
  'customers.concentration': 'kpi_customer_quality',
  'vendors.spend': 'kpi_vendor_quality',
  'vendors.category_spend': 'kpi_vendor_quality',
  'vendors.payment_punctuality': 'kpi_vendor_quality',
  'vendors.billing_lag': 'kpi_vendor_quality',
  'vendors.delivery': 'kpi_vendor_quality',
  'sales.revenue_by_kind': 'kpi_sales_quality',
  'sales.revenue_by_service': 'kpi_sales_quality',
  'sales.room_margin': 'kpi_sales_quality',
  'items.unit_prices': 'kpi_item_margins',
  'items.product_margin': 'kpi_item_margins',
  'projects.hours': 'kpi_project_hours',
  'projects.margin': 'kpi_project_margin',
  'items.vendor_margin': 'kpi_item_margins',
  'cash.bank_inflows': 'kpi_bank_movements',
  'cash.bank_outflows': 'kpi_bank_movements',
  'cash.bank_unallocated': 'kpi_bank_movements',
};

/// The functions a batch answered before it answered every series.
const _batchedBefore = {'kpi_seat_capacity', 'kpi_finance_summary'};

/// What every function answers here, with a little of each figure.
Map<String, Object?> _answer(String function) => {
  'from': '2026-05',
  'to': '2026-05',
  'currency': 'EUR',
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': '2026-05-15T10:00:00Z',
  ...switch (function) {
    'kpi_seat_capacity' => {
      'from': '2026-05-01T00:00:00Z',
      'to': '2026-06-01T00:00:00Z',
      'physical_seat_hours': 100,
      'offered_seat_hours': 100,
      'reserved_seat_hours': 25,
      'reserved_outside_offered_seat_hours': 0,
      'overlapping_seat_hours': 0,
      'seats': 1,
      'rooms_without_seats': 0,
      'offered_room_hours': 0,
      'reserved_room_hours': 0,
    },
    'kpi_sessions' => {
      'from': '2026-05-01T00:00:00Z',
      'to': '2026-06-01T00:00:00Z',
      'sessions': 5,
      'figures': {
        for (final id in heldKpiIds) id: {'numerator': 3, 'denominator': 4},
      },
    },
    'kpi_session_sales' => {
      'currencies': [
        {
          'currency': 'EUR',
          'invoiced_minor': 1000,
          'received_minor': 500,
          'value_minor': 400,
          'not_used_minor': 0,
          'not_allocated_minor': 0,
          'parts': <Object?>[],
        },
      ],
      'parts_overlap': false,
    },
    'kpi_finance_summary' => {
      'invoiced_minor': '1000',
      'credit_notes_minor': '0',
      'collected_minor': '500',
      'invoices': 1,
      'matches': 1,
    },
    'kpi_purchases_summary' => {
      'ap_outstanding_minor': '1000',
      'member_due_minor': '100',
      'pending_count': 1,
      'pending_minor': '100',
      'outflows_minor': '100',
      'outflows': 1,
    },
    'kpi_costs_summary' => {
      'operating_costs_minor': '1000',
      'net_sales_minor': '2000',
      'contribution_minor': '1000',
      'acquisitions_minor': '0',
      'book_depreciation_minor': '10',
      'after_depreciation_minor': '990',
      'unbilled_minor': '50000',
      'unbilled_overdue_minor': '0',
      'unbilled_upcoming_minor': '50000',
      'forecast_minor': '1000',
      'unresolved_lines': 0,
      'unqualified_lines': 0,
    },
    'kpi_cost_allocation' => {
      'operating_costs_minor': '1000',
      'direct_minor': '500',
      'shared_minor': '500',
      'unallocated_minor': '0',
      'conflicting_lines': 0,
      'resources': const <Object?>[],
      'sites': const <Object?>[],
      'rules': const <Object?>[],
    },
    'kpi_customer_quality' => {
      'names_visible': false,
      'payment': {'cohorts': const <String, Object?>{}},
      'credit': {'credit_notes': 0, 'net_unknown': 0, 'credited_minor': '0', 'write_offs': 0, 'written_off_minor': '0'},
      'concentration': {
        'top_count': 5,
        'customers': 1,
        'net_minor': '1000',
        'top_net_minor': '1000',
        'net_unknown': 0,
        'debtors': 0,
        'open_minor': '0',
        'top_open_minor': '0',
      },
    },
    'kpi_vendor_quality' => {
      'spend': {
        'documents': 1,
        'credit_notes': 0,
        'cost_minor': '1000',
        'credited_minor': '0',
        'unassigned_minor': '0',
        'top_count': 5,
        'suppliers': 1,
        'top_cost_minor': '1000',
      },
      'categories': {'categories': 0},
      'payment': {'cohorts': const <String, Object?>{}},
      'billing_lag': {'documents': 1, 'undated': 0, 'lag_days': 3},
    },
    'kpi_sales_quality' => {
      'revenue': {'invoices': 1, 'lines': 1, 'net_unknown_lines': 0, 'net_minor': '1000', 'gross_minor': '1200'},
      'services': {'services': 1, 'net_minor': '1000'},
    },
    'kpi_item_margins' => {
      'unit_prices': {'items': 1, 'lines': 1, 'unresolved_lines': 0, 'ambiguous_lines': 0, 'cost_minor': '1000'},
      'products': {
        'items': 1,
        'uncosted': 0,
        'unresolved_cost_lines': 0,
        'revenue_minor': '1000',
        'costed_revenue_minor': '1000',
        'cost_minor': '500',
        'margin_minor': '500',
      },
      'vendors': {'suppliers': 1, 'premium_minor': '0'},
    },
    'kpi_bank_movements' => {'accounts': const <Object?>[]},
    'kpi_project_hours' => projectHoursAnswer(),
    'kpi_project_margin' => projectMarginAnswer(),
    _ => {'value': 3, 'count': 3},
  },
};

/// How often each server function was read, and when.
class _Server {
  _Server({this.refuseSeries = false});

  /// A server from before the windowed series: it answers seat use and the
  /// finance figures in a batch, and refuses the rest as unsupported.
  final bool refuseSeries;

  /// The single reads of a function, and the batches that carried it.
  final reads = <String, int>{};

  /// Every read in the order it arrived: `figure` alone, `series` in a batch.
  final order = <(String function, String kind)>[];

  /// The calls that reached the server: one per single read, one per batch.
  int requests = 0;

  /// The most different functions one batch asked for.
  int functionsPerBatch = 0;

  /// The first month of each request of a batch, by function.
  final months = <String, List<String?>>{};

  /// A single read of [function].
  Map<String, Object?> single(String function) {
    requests++;
    reads.update(function, (n) => n + 1, ifAbsent: () => 1);
    order.add((function, 'figure'));
    return _answer(function);
  }
}

/// The server's batch: one call, whatever it carries.
class _Batch implements KpiBatchReader {
  _Batch(this.server);

  final _Server server;

  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async {
    server.requests++;
    final functions = {for (final r in requests) _functions[r.metricId]!};
    if (functions.length > server.functionsPerBatch) server.functionsPerBatch = functions.length;
    for (final f in functions) {
      server.reads.update(f, (n) => n + 1, ifAbsent: () => 1);
      // the classes held have no single reader: their figure is a batch of one
      final alone = (f == 'kpi_sessions' || f == sessionSalesFunction) && requests.length == 1;
      server.order.add((f, alone ? 'figure' : 'series'));
      server.months[f] = [
        for (final r in requests)
          if (_functions[r.metricId] == f) r.fromMonth,
      ];
    }
    return [
      for (final r in requests)
        biBatchEntryFromJson(
          r,
          server.refuseSeries && !_batchedBefore.contains(_functions[r.metricId])
              ? {'ok': false, 'code': PgCode.featureNotSupported, 'message': 'unsupported metric'}
              : {'ok': true, 'result': _answer(_functions[r.metricId]!)},
        ),
    ];
  }
}

/// The finance summary, one period at a time.
class _Finance implements FinanceKpiRepository {
  _Finance(this.server);

  final _Server server;

  @override
  Future<FinanceSummaryKpi> summary(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      financeSummaryFromJson(server.single('kpi_finance_summary'));
}

/// The purchase summary, one period at a time.
class _Purchases implements PurchaseKpiRepository {
  _Purchases(this.server);

  final _Server server;

  @override
  Future<PurchaseSummaryKpi> summary(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      purchaseSummaryFromJson(server.single('kpi_purchases_summary'));
}

/// The cost summary, one period at a time.
class _Costs implements CostKpiRepository {
  _Costs(this.server);

  final _Server server;

  @override
  Future<CostSummaryKpi> summary(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      costSummaryFromJson(server.single('kpi_costs_summary'));
}

/// The cost allocation, one period at a time; its rules are never read here.
class _Allocation extends UnavailableCostAllocationRepository {
  const _Allocation(this.server);

  final _Server server;

  @override
  Future<CostAllocationKpi> summary(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      costAllocationFromJson(server.single('kpi_cost_allocation'));
}

/// The bank movements, one period at a time.
class _Bank implements BankKpiRepository {
  _Bank(this.server);

  final _Server server;

  @override
  Future<BankMovementsKpi> movements(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      bankMovementsFromJson(server.single('kpi_bank_movements'));
}

/// The customer figures, one period at a time.
class _Customers implements CustomerKpiRepository {
  _Customers(this.server);

  final _Server server;

  @override
  Future<CustomerQualityKpi> quality(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      customerQualityFromJson(server.single('kpi_customer_quality'));
}

/// The vendor figures, one period at a time.
class _Vendors implements VendorKpiRepository {
  _Vendors(this.server);

  final _Server server;

  @override
  Future<VendorQualityKpi> quality(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      vendorQualityFromJson(server.single('kpi_vendor_quality'));
}

/// The sales figures, one period at a time.
class _Sales implements SalesKpiRepository {
  _Sales(this.server);

  final _Server server;

  @override
  Future<SalesQualityKpi> quality(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      salesQualityFromJson(server.single('kpi_sales_quality'));
}

/// The item figures, one period at a time.
class _Items implements ItemKpiRepository {
  _Items(this.server);

  final _Server server;

  @override
  Future<ItemMarginsKpi> quality(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      itemMarginsFromJson(server.single('kpi_item_margins'));
}

/// The figures over the projects, one period at a time.
class _Projects implements ProjectKpiRepository {
  _Projects(this.server);

  final _Server server;

  @override
  Future<ProjectHoursKpi> hours(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectHoursFromJson(server.single('kpi_project_hours'));

  @override
  Future<ProjectMarginKpi> margin(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectMarginFromJson(server.single('kpi_project_margin'));
}

/// The overview's own counts, one period at a time.
class _Current implements OverviewKpiRepository {
  _Current(this.server);

  final _Server server;

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async => overviewFigureFromJson(server.single(_functions[kpiId]!));
}

/// The registry's settings, with the evolution looking back over [months].
SettingsSet _settings(int months) {
  final rows = jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List;
  final base = SettingsSet.defaults([for (final r in rows) SettingDefinition.fromJson(r)]);
  return SettingsSet(base.definitions, {...base.effective, 'bi.series_months': months});
}

/// Opens the overview with every module on, over a [_Server], and lets it
/// settle; [refuseSeries] is a server that knows no windowed series.
Future<_Server> _visit(WidgetTester tester, {required int months, bool refuseSeries = false}) async {
  final server = _Server(refuseSeries: refuseSeries);
  await pumpApp(
    tester,
    const WorkspaceOverviewScreen(),
    size: const Size(1440, 6000),
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(kTestNow),
        financeKpis: _Finance(server),
        customerKpis: _Customers(server),
        vendorKpis: _Vendors(server),
        salesKpis: _Sales(server),
        itemKpis: _Items(server),
        projectKpis: _Projects(server),
      ),
      enabledFeaturesSyncProvider.overrideWithValue({for (final m in biModules) ...{m.feature, ...m.alsoRequires}}),
      myPermissionsProvider.overrideWithValue({for (final m in biModules) ...m.permissions}),
      attentionProvider.overrideWith((ref) async => const []),
      activeSettingsProvider.overrideWithValue(_settings(months)),
      biBatchReaderProvider.overrideWithValue(BiQueryCoordinator(_Batch(server), batchMax: () => 60)),
      purchaseKpiRepositoryProvider.overrideWithValue(_Purchases(server)),
      costKpiRepositoryProvider.overrideWithValue(_Costs(server)),
      costAllocationRepositoryProvider.overrideWithValue(_Allocation(server)),
      bankKpiRepositoryProvider.overrideWithValue(_Bank(server)),
      overviewKpiRepositoryProvider.overrideWithValue(_Current(server)),
    ],
  );
  await tester.pumpAndSettle();
  await openMoreFigures(tester);
  expect(tester.takeException(), isNull);
  return server;
}

void main() {
  test('each module is drawn from the function that computes it', () {
    for (final m in biModules) {
      final figure = BiWindowedFigure.ofModule(m.id);
      // neither the figures of the classes held nor seat use are windows of whole months
      final own = heldKpiIds.contains(m.id)
          ? 'kpi_sessions'
          : isSessionSalesKpi(m.id)
          ? sessionSalesFunction
          : 'kpi_seat_capacity';
      expect(figure?.function ?? own, _functions[m.id], reason: m.id);
    }
  });

  test('a series request names its function; a single metric never does', () {
    final series = BiBatchRequest.windowed(
      key: '0',
      figure: BiWindowedFigure.costs,
      fromMonth: '2026-04',
      toMonth: '2026-04',
    );
    expect(series.toJson(), {
      'request_key': '0',
      'metric_id': 'purchases.operating_costs',
      'metric_version': 1,
      'function': 'kpi_costs_summary',
      'from_month': '2026-04',
      'to_month': '2026-04',
    });
    const single = BiBatchRequest.finance(
      key: '0',
      metricId: 'purchases.operating_costs',
      fromMonth: '2026-04',
      toMonth: '2026-04',
    );
    expect(single.toJson(), isNot(contains('function')));
    expect(single.identity, isNot(series.identity), reason: 'the two answers have different shapes');
  });

  test('a reader that is replaced sends nothing more', () async {
    final server = _Server();
    final reader = BiQueryCoordinator(_Batch(server), batchMax: () => 60);
    unawaited(
      reader.read('ws', [
        BiBatchRequest.windowed(key: '0', figure: BiWindowedFigure.costs, fromMonth: '2026-04', toMonth: '2026-04'),
      ]),
    );
    reader.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(server.requests, 0);
  });

  test('a series longer than a batch leaves in several, in order', () async {
    final server = _Server();
    final reader = BiQueryCoordinator(_Batch(server), batchMax: () => 10);
    final entries = await reader.read('ws', [
      for (var i = 0; i < 24; i++)
        BiBatchRequest.windowed(
          key: '$i',
          figure: BiWindowedFigure.costs,
          fromMonth: '${2000 + i}-01',
          toMonth: '${2000 + i}-01',
        ),
    ]);
    expect(server.requests, 3);
    expect([for (final e in entries) e.key], [for (var i = 0; i < 24; i++) '$i']);
    expect(entries.every((e) => e.figure is CostSummaryKpi), isTrue);
  });

  for (final months in [13, 24]) {
    testWidgets('a visit looking back $months months reads each figure at most twice', (tester) async {
      final server = await _visit(tester, months: months);
      printOnFailure('${server.requests} requests: ${server.reads}');
      expect(server.reads.keys.toSet(), _functions.values.toSet(), reason: 'every module is on the page');
      expect(
        {
          for (final MapEntry(:key, :value) in server.reads.entries)
            if (value > 2) key: value,
        },
        isEmpty,
        reason: 'this month, and its series: the length of the series costs no read',
      );
      // two more than before the amounts of the classes: their period and their series; and four more for the hours
      // and the margin over the projects, which have rights of their own and so are two functions
      expect(server.requests, lessThan(46));
    });
  }

  testWidgets('the series of a figure is one call with its periods, the newest first', (tester) async {
    final server = await _visit(tester, months: 13);
    expect(server.months['kpi_costs_summary'], hasLength(13), reason: 'seven modules share these thirteen periods');
    expect(server.months['kpi_costs_summary']!.first, '2026-05');
    expect(server.months['kpi_costs_summary']!.last, '2025-05');
    expect(server.functionsPerBatch, lessThanOrEqualTo(2),
        reason: 'only seat use and the finance summary travel together: a slow figure never spends the time of another');
  });

  testWidgets('a figure is shown before its series is asked for', (tester) async {
    final server = await _visit(tester, months: 13);
    // what is only of today has no series
    final ofToday = {for (final k in firstFigureKpis) _functions[k.id]};
    for (final f in ofToday) {
      expect(server.order.indexOf((f!, 'figure')), isNonNegative, reason: f);
      expect(server.order.indexOf((f, 'series')), -1, reason: f);
    }
    for (final f in _functions.values.toSet().difference({'kpi_seat_capacity', ...ofToday})) {
      final figure = server.order.indexOf((f, 'figure'));
      final series = server.order.indexOf((f, 'series'));
      expect(figure, isNonNegative, reason: f);
      expect(series, greaterThan(figure), reason: f);
    }
  });

  testWidgets('a server without the series still shows the figures, with no comparison', (tester) async {
    await _visit(tester, months: 13, refuseSeries: true);
    final tile = find.byKey(const ValueKey('overview-tile-purchases.operating_costs'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('overview-value-purchases.operating_costs'))).data,
      contains('10'),
    );
    expect(find.descendant(of: tile, matching: find.byType(KpiTrendMark)), findsNothing);
  });
}

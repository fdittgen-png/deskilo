// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Overview by the kind of business: the four figures the kind reads first, the next one in place of one that is
// switched off, not readable or without an answer, what is pinned before them, and everything else under "More
// figures". On a phone, a tablet and a desk, with doubled text and in German; while a read is on its way, after one
// failed, and on a server that does not know the figures yet.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_overview_layout.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/my_business_kinds.dart';
import 'package:deskilo/features/workspace/domain/overview_kind_figures.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _computed = '2026-05-15T10:00:00Z';

/// The kind of the business, as the server names it; null for one that chose none.
class _Kind implements MyBusinessKindsReader {
  _Kind(this.code);

  final String? code;

  @override
  Future<Map<String, String>> read() async => {'ws-1': ?code};
}

/// Answers every figure of the Overview with 3, or as [answers] say; [failing] ones fail while they are named there,
/// [older] ones are unknown to the server, and [waiting] ones are answered once it is completed.
class _Overview implements OverviewKpiRepository {
  _Overview({this.answers = const {}, this.failing = const {}, this.older = const {}, this.waiting});

  final Map<String, Map<String, Object?>> answers;
  Set<String> failing;
  final Set<String> older;
  final Completer<void>? waiting;

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    await waiting?.future;
    if (failing.contains(kpiId)) throw const SocketException('offline');
    if (older.contains(kpiId)) throw const KpiUnavailable('older_server');
    return overviewFigureFromJson({
      'kpi': kpiId, 'version': 2, 'value': 3, 'count': 3, 'currency': 'EUR', 'days': 7, 'computed_at': _computed, //
      ...?answers[kpiId],
    });
  }
}

/// The invoices of the month: 1200.00, or the refusal of a server that does not answer without the status page.
class _Finance implements FinanceKpiRepository {
  _Finance({this.refuses = false});

  final bool refuses;

  @override
  Future<FinanceSummaryKpi> summary(String workspaceId, {required String fromMonth, required String toMonth}) async {
    if (refuses) throw const KpiForbidden();
    return FinanceSummaryKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      currency: 'EUR',
      invoicedMinor: 120000,
      creditNotesMinor: 0,
      collectedMinor: 0,
      invoices: 4,
      matches: 0,
      quality: const {},
      reasons: const [],
      computedAt: DateTime.utc(2026, 5, 15),
    );
  }
}

const _features = {
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.invoiceCreditNotes,
  WorkspaceFeature.billingCustomers,
  WorkspaceFeature.workspaceOverview,
  WorkspaceFeature.sessions,
  WorkspaceFeature.sessionPasses,
  WorkspaceFeature.sessionAppointments,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.purchases,
  WorkspaceFeature.customerQuotes,
  WorkspaceFeature.counterReceipts,
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.stockReorder,
  WorkspaceFeature.biReportDesigner,
};
const _rights = {
  WorkspacePermission.viewAnalytics,
  WorkspacePermission.viewFinances,
  WorkspacePermission.viewRoster,
  WorkspacePermission.viewStock,
  WorkspacePermission.manageServices,
};

/// The Overview of a business of [kind], [width] wide.
Future<void> _open(
  WidgetTester tester, {
  String? kind = 'studio',
  double width = 1440,
  Locale locale = const Locale('en'),
  double textScale = 1,
  Set<WorkspaceFeature> features = _features,
  Set<WorkspacePermission> rights = _rights,
  _Overview? overview,
  _Finance? finance,
  List<String>? pinned,
}) async {
  await pumpApp(
    tester,
    const WorkspaceOverviewScreen(),
    size: Size(width, 6000),
    locale: locale,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(kTestNow),
        financeKpis: finance ?? _Finance(),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(rights),
      attentionProvider.overrideWith((ref) async => const []),
      myBusinessKindsReaderProvider.overrideWithValue(_Kind(kind)),
      overviewKpiRepositoryProvider.overrideWithValue(overview ?? _Overview()),
      if (pinned != null)
        biViewsProvider('ws-1').overrideWith(
          (ref) async => [
            BiSavedView(
              id: 'v-1',
              scope: BiViewScope.private,
              name: 'Overview',
              definition: BiViewDefinition.ofReport(biOverviewReport(pinned, title: 'Overview')),
              isDefault: false,
              revision: 1,
              mine: true,
            ),
          ],
        ),
    ],
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// The figures on the page in reading order, by their module.
List<String> _tiles(WidgetTester tester) {
  const prefix = 'overview-tile-';
  final found = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));
  return [
    for (final e in found.evaluate()) (e.widget.key! as ValueKey<String>).value.substring(prefix.length),
  ];
}

/// The four of each kind, as the Overview shows them in a business with every function on.
const _four = <String, List<String>>{
  'studio': ['sessions.places_booked_ahead', 'sessions.passes_ending', 'finance.invoiced', 'sales.open_receivables'],
  'practice': ['sessions.appointments_ahead', 'sales.open_receivables', 'finance.invoiced', 'purchases.open_payables'],
  'salon': ['sessions.appointments_ahead', 'sales.open_receivables', 'finance.invoiced', 'purchases.open_payables'],
  'shop': ['sales.counter_today', 'stock.below_minimum', 'purchases.open_payables', 'sales.open_receivables'],
  'freelancer': ['finance.invoiced', 'sales.open_receivables', 'sales.open_quotes', 'purchases.open_payables'],
  'service': ['finance.invoiced', 'sales.open_receivables', 'sales.open_quotes', 'purchases.open_payables'],
  'association': [
    activeMembershipsKpiId, 'sales.open_receivables', 'operations.pending_actions_current', 'purchases.open_payables', //
  ],
  // without places to book the row goes on with the next one
  'coworking': [activeMembershipsKpiId, 'finance.invoiced', 'sales.open_receivables', 'purchases.open_payables'],
};

/// The kinds of business the server knows, read from its migrations.
Set<String> _serverKinds() {
  final insert = RegExp(r'insert into public\.business_kinds \([^)]*\)\s*values([\s\S]*?)on conflict');
  final row = RegExp(r"\(\s*'([a-z_]+)',\s*\d+");
  return {
    for (final f in Directory('supabase/migrations').listSync().whereType<File>())
      if (f.path.endsWith('.sql'))
        for (final i in insert.allMatches(f.readAsStringSync()))
          for (final r in row.allMatches(i.group(1)!)) r.group(1)!,
  };
}

/// Opens "More figures".
Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('overview-more')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// How many of the first figures stand in the first row.
int _inFirstRow(WidgetTester tester, List<String> ids) {
  double top(String id) => tester.getTopLeft(find.byKey(ValueKey('overview-tile-$id'))).dy;
  return ids.where((id) => top(id) == top(ids.first)).length;
}

void main() {
  testWidgets("a studio's first tile is places booked", (tester) async {
    await _open(tester);
    expect(_tiles(tester).first, 'sessions.places_booked_ahead');
  });

  test('every kind of business the server knows has a row longer than four, of figures that exist', () {
    final kinds = _serverKinds();
    expect(kinds, containsAll(['coworking', 'studio', 'practice', 'salon', 'service', 'freelancer', 'shop', 'association']));
    final known = {for (final m in biModules) m.id};
    for (final code in kinds) {
      final row = overviewKindFigures[KnownBusinessKind.fromCode(code)];
      expect(row, isNotNull, reason: '$code has no figures of its own');
      expect(row!.length, greaterThan(overviewFirstCount), reason: code);
      expect(row.toSet(), hasLength(row.length), reason: '$code names a figure twice');
      expect(known, containsAll(row), reason: code);
    }
  });

  for (final MapEntry(key: kind, value: four) in _four.entries) {
    for (final (width, inRow) in [(390.0, 2), (768.0, 4), (1440.0, 4)]) {
      testWidgets('$kind, ${width.toInt()} px: its four, $inRow in a row', (tester) async {
        await _open(tester, kind: kind, width: width);
        expect(_tiles(tester), four);
        expect(_inFirstRow(tester, four), inRow);
        expect(find.text('Not available'), findsNothing);
      });
    }
  }

  testWidgets('no kind chosen, and a kind this app does not know, read the row of a coworking space', (tester) async {
    await _open(tester, kind: null);
    expect(_tiles(tester), _four['coworking']);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, kind: 'observatory');
    expect(_tiles(tester), _four['coworking']);
  });

  testWidgets('with passes switched off the next figure moves up', (tester) async {
    await _open(tester, features: _features.difference({WorkspaceFeature.sessionPasses}));
    expect(_tiles(tester), [
      'sessions.places_booked_ahead', 'finance.invoiced', 'sales.open_receivables', activeMembershipsKpiId, //
    ]);
  });

  testWidgets('without the right to the money there is none of it, and no gap', (tester) async {
    await _open(tester, rights: _rights.difference({WorkspacePermission.viewFinances}));
    const four = [
      'sessions.places_booked_ahead', 'sessions.passes_ending', activeMembershipsKpiId, 'sessions.appointments_ahead', //
    ];
    expect(_tiles(tester), four);
    expect(_inFirstRow(tester, four), 4);
    await _openMore(tester);
    expect(_tiles(tester).where((id) => id.startsWith('sales.') || id.startsWith('finance.')), isEmpty);
  });

  testWidgets('what is pinned stands before the four and only once', (tester) async {
    await _open(tester, pinned: ['finance.invoiced', 'sales.open_quotes']);
    expect(_tiles(tester), [
      'finance.invoiced', 'sales.open_quotes', //
      'sessions.places_booked_ahead', 'sessions.passes_ending', 'sales.open_receivables', activeMembershipsKpiId, //
    ]);
    await _openMore(tester);
    final all = _tiles(tester);
    expect(all.toSet(), hasLength(all.length));
  });

  testWidgets('while they are read four places are held, and nothing is a number', (tester) async {
    final waiting = Completer<void>();
    await _open(tester, overview: _Overview(waiting: waiting));
    expect(_tiles(tester), isEmpty);
    expect(find.text('…'), findsNWidgets(4));
    expect(find.byKey(const ValueKey('overview-more')), findsNothing);
    waiting.complete();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_tiles(tester), _four['studio']);
    expect(find.text('…'), findsNothing);
  });

  testWidgets('a figure whose read failed keeps its place, says so and is read again', (tester) async {
    final overview = _Overview(failing: {'sessions.passes_ending'});
    await _open(tester, overview: overview);
    // the read itself is tried twice more before it says that it failed
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(_tiles(tester), _four['studio']);
    final value = find.byKey(const ValueKey('overview-value-sessions.passes_ending'));
    expect(tester.widget<Text>(value).data, isNot(anyOf('0', '3', '…')));
    overview.failing = const {};
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('overview-tile-sessions.passes_ending')),
        matching: find.byType(TextButton),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<Text>(value).data, '3');
  });

  testWidgets('a figure without an answer gives up its place and says so among the others', (tester) async {
    await _open(
      tester,
      overview: _Overview(
        answers: {
          'sessions.passes_ending': {'value': null, 'quality': ['unavailable']},
        },
      ),
    );
    expect(_tiles(tester), isNot(contains('sessions.passes_ending')));
    expect(_tiles(tester), hasLength(4));
    await _openMore(tester);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('overview-value-sessions.passes_ending'))).data,
      'Not available',
    );
  });

  testWidgets('amounts in two currencies stand below each other and are not added', (tester) async {
    await _open(
      tester,
      overview: _Overview(
        answers: {
          'sales.open_receivables': {
            'value': null,
            'quality': ['unavailable'],
            'reasons': ['several_currencies'],
            'amounts': [
              {'currency': 'CHF', 'amount_minor': '30000', 'count': 1},
              {'currency': 'EUR', 'amount_minor': '1250000', 'count': 2},
            ],
          },
        },
      ),
    );
    expect(_tiles(tester), _four['studio']);
    final said = tester.widget<Text>(find.byKey(const ValueKey('overview-value-sales.open_receivables'))).data!;
    expect(said.split('\n'), [allOf(contains('CHF'), contains('300')), contains('12,500')]);
  });

  testWidgets('a server from before these figures: they are nowhere, and the others are there', (tester) async {
    await _open(
      tester,
      kind: 'practice',
      overview: _Overview(older: {for (final k in firstFigureKpis) k.id}),
      finance: _Finance(refuses: true),
    );
    expect(_tiles(tester), ['sessions.passes_ending', 'sessions.places_booked_ahead', activeMembershipsKpiId]);
    await _openMore(tester);
    final all = _tiles(tester);
    expect(all, isNot(contains('finance.invoiced')));
    expect(all.toSet().intersection({for (final k in firstFigureKpis) k.id}), isEmpty);
    expect(all, contains('sales.overdue_receivables'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('"More figures" is closed, and holds every other figure once it is opened', (tester) async {
    await _open(tester);
    expect(find.byKey(const ValueKey('overview-group-sales')), findsNothing);
    await _openMore(tester);
    expect(find.byKey(const ValueKey('overview-group-sales')), findsOneWidget);
    expect(_tiles(tester), containsAll(['sales.open_quotes', 'stock.below_minimum', 'purchases.open_payables']));
  });

  testWidgets('doubled text on a phone, and German, fit', (tester) async {
    await _open(tester, width: 390, textScale: 2);
    expect(_tiles(tester), _four['studio']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, width: 390, kind: 'practice', locale: const Locale('de'));
    expect(find.text('Termine, nächste 7 Tage'), findsOneWidget);
    expect(find.text('Weitere Zahlen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the invoices of the month are there with the Overview or the status page, and open no page by themselves', () {
    bool there(Set<WorkspaceFeature> on) =>
        visibleBiModules(on, WorkspacePermission.values.toSet()).any((m) => m.id == 'finance.invoiced');
    expect(there({WorkspaceFeature.invoicing, WorkspaceFeature.workspaceOverview}), isTrue);
    expect(there({WorkspaceFeature.invoicing, WorkspaceFeature.workspaceStatus}), isTrue);
    expect(there({WorkspaceFeature.workspaceOverview, WorkspaceFeature.workspaceStatus}), isFalse);
    expect(
      biAvailable(features: {WorkspaceFeature.invoicing}, permissions: WorkspacePermission.values.toSet()),
      isFalse,
    );
  });

  test('each of the six opens the list its number comes from', () {
    final routes = {for (final m in biModules) if (m.drill?.fromTile ?? false) m.id: m.drill!.address};
    expect(routes, {
      classPlacesKpiId: '/bi/classes',
      passesEndingKpiId: '/bi/passes',
      openReceivablesKpiId: '/invoices?show=open',
      counterTodayKpiId: '/till/receipts',
      openQuotesKpiId: '/money/quotes',
      openPayablesKpiId: '/money/purchases',
      appointmentsAheadKpiId: '/calendar?board=sessions',
      stockBelowMinimumKpiId: '/stock/reorder',
    });
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three amounts of the classes as cards of the analysis, from answers as the server writes them: one read for the
// three, currencies apart, what no class carries in words, and nothing asked without the right to the finances.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_session_rows_open.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/session_rows_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/recording_switch.dart';

const _three = [salesInvoicedKpiId, salesReceivedKpiId, sessionsValueKpiId];
const _all = {
  WorkspacePermission.viewAnalytics,
  WorkspacePermission.viewFinances,
  WorkspacePermission.viewRoster,
  WorkspacePermission.viewPersonalData,
};

Map<String, Object?> _amounts(int invoiced, int received, int value) =>
    {'invoiced_minor': invoiced, 'received_minor': received, 'value_minor': value};

/// One currency's entry as `kpi_session_sales` writes it.
Map<String, Object?> _currency(
  String code,
  int invoiced,
  int received,
  int value, {
  int notUsed = 0,
  int membership = 0,
  List<Map<String, Object?>> parts = const [],
}) => {
  'currency': code,
  ..._amounts(invoiced, received, value),
  'not_used_minor': notUsed,
  'not_allocated_minor': membership,
  'parts': parts,
};

/// The classes of the week as `kpi_sessions` writes them, with one part for a cut.
Map<String, Object?> _held(String? cut) {
  final group = {
    'sessions': 3,
    'figures': {for (final id in heldKpiIds) id: {'numerator': 39, 'denominator': 52}},
  };
  return {
    'from': '2026-06-29T00:00:00Z', 'to': '2026-07-06T00:00:00Z', 'computed_at': '2026-07-10T12:00:00Z', //
    'cut': cut, ...group, 'quality': <String>[], 'reasons': <String>[], 'others': null, 'parts_overlap': false,
    'parts': [if (cut != null) {'key': 'y', 'name': 'Yoga', ...group}],
  };
}

/// Answers the batch as the server writes it, and counts what is asked.
class _Server implements KpiBatchReader {
  List<Map<String, Object?>> currencies = [];
  List<String> reasons = [];
  bool overlap = false, absent = false;
  final asked = <List<BiBatchRequest>>[];

  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async {
    asked.add(requests);
    return [
      for (final r in requests)
        biBatchEntryFromJson(
          r,
          absent
              ? {'ok': false, 'code': PgCode.featureNotSupported, 'message': 'no'}
              : {
                  'ok': true,
                  'metric_version': 1,
                  'result': !isSessionSalesKpi(r.metricId) ? _held(r.sessions!.cut?.name) : {
                    'kpi': 'sessions.sales',
                    'cut': r.sessions!.cut?.name,
                    'computed_at': '2026-07-10T12:00:00Z',
                    'currencies': currencies,
                    'parts_overlap': overlap,
                    'quality': [if (reasons.contains('group_too_small')) 'unavailable'],
                    'reasons': reasons,
                  },
                },
        ),
    ];
  }
}

/// Answers the rows page by page, and holds what was asked.
class _Rows implements SessionRowsRepository {
  final pages = <Object Function(String metricId)>[];
  final asked = <({String metricId, DateTime from, DateTime to, BiFigureFilter? filter, Object? after})>[];

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async {
    asked.add((metricId: metricId, from: from, to: to, filter: filter, after: after));
    return switch (pages.removeAt(0)(metricId)) {
      final Map<String, Object?> json => sessionRowsFromJson(json, metricId),
      final Exception failure => throw failure,
      final other => throw StateError('$other'),
    };
  }
}

/// A used place or a document as `kpi_session_sale_rows_v1` writes it.
Map<String, Object?> _sale(int minor, {String currency = 'GBP', String? session, String kind = 'pass'}) => {
  'at': '2026-07-01T09:00:00Z', 'kind': kind, 'amount_minor': minor, 'currency': currency, //
  'number': null, 'open': false, 'day_only': false, 'session_id': session, 'service': 'Yoga',
};

/// The class [id] as `kpi_session_rows_v1` writes it, with the fee [fee] in pence or none.
Map<String, Object?> _class(String id, {int? fee, String currency = 'GBP', String at = '2026-07-01T09:00:00Z'}) => {
  'session_id': id, 'starts_at': at, 'service': 'Yoga', 'room': 'Blue room', 'offered': 12, 'taken': 10, 'came': 10, //
  'not_come': 0, 'attendance_open': 0, 'late_cancellations': 0, 'waiting': 0,
  if (fee != null) 'fee': {'amount_minor': fee, 'currency': currency},
};

/// The functions the figures of the classes ask for, then the rights and the functions the fees of teachers ask for.
const _classesOn = {WorkspaceFeature.workspaceOverview, WorkspaceFeature.sessions};
const _feeRights = {..._all, WorkspacePermission.managePurchases};
const _feesOn = {..._classesOn, WorkspaceFeature.sessionFreelanceFees, WorkspaceFeature.purchases};

/// A page of rows as the server writes it.
Object Function(String) _page(List<Object?> rows, {Object? next, bool withheld = false}) =>
    (_) => {'rows': rows, 'next': next, 'withheld': withheld};

Future<void> _pump(
  WidgetTester tester,
  _Server server,
  _Rows rows, {
  List<String> ids = _three,
  Map<String, String> query = const {'grain': 'week', 'at': '2026-W27'},
  Set<WorkspacePermission> rights = _all,
  double width = 1440,
  double text = 1,
  BiFigureFilter? filter,
  Set<WorkspaceFeature> features = _classesOn,
  RecordingOverride? film,
}) async {
  tester.view
    ..physicalSize = Size(width, 6000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final id in ids)
                  BiModuleSection(
                    module: biModules.firstWhere((m) => m.id == id),
                    query: BiQueryContext.parse(query),
                    card: filter == null
                        ? null
                        : (module: biModules.first, filter: filter, unapplied: false, refused: false),
                  ),
              ],
            ),
          ),
        ),
      ),
      GoRoute(path: '/sessions/roster/:id', builder: (_, s) => Text('class ${s.pathParameters['id']}')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(DateTime.utc(2026, 7, 10, 12))),
        biBatchReaderProvider.overrideWithValue(server),
        sessionRowsRepositoryProvider.overrideWithValue(rows),
        myPermissionsProvider.overrideWithValue(rights),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        ?film?.override,
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses [target] and waits for what it opens or reads.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Presses Enter on what has the focus.
Future<void> _enter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

/// Opens the rows of [id]'s figure.
Future<void> _open(WidgetTester tester, String id) async {
  await _tap(tester, _key('bi-session-rows-$id'));
}

void main() {
  late _Server server;
  late _Rows rows;
  setUp(() {
    server = _Server()..currencies = [_currency('GBP', 71900, 66000, 40000, notUsed: 6000, membership: 5900)];
    rows = _Rows();
  });

  for (final (width, text) in [(390.0, 1.0), (768.0, 1.0), (1440.0, 1.0), (390.0, 2.0)]) {
    testWidgets('three amounts beside each other at ${width.toInt()} px, text ${text}x', (tester) async {
      await _pump(tester, server, rows, width: width, text: text);
      expect(
        [for (final t in tester.widgetList<Text>(_key('bi-value'))) t.data],
        ['£719.00', '£660.00', '£400.00'],
      );
      expect(server.asked, hasLength(2), reason: 'one read of the period, one of the evolution');
      expect(find.text('Sold, not used yet: £60.00'), findsOneWidget);
      expect(find.text('For memberships, not shared per visit: £59.00'), findsOneWidget);
      expect(find.textContaining('1,779'), findsNothing, reason: 'the three are never added');
      expect(tester.takeException(), isNull);
      rows.pages.add(_page([_sale(71900)]));
      await _open(tester, salesInvoicedKpiId);
      expect(find.descendant(of: find.byType(BiFigureRows), matching: _key('session-row-0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('two currencies stand apart, each opens its own rows, and their sum is the figure', (tester) async {
    server.currencies = [_currency('EUR', 1000, 1000, 1000), _currency('GBP', 3000, 3000, 3000)];
    await _pump(tester, server, rows, ids: const [sessionsValueKpiId]);
    expect([for (final t in tester.widgetList<Text>(_key('bi-value'))) t.data], ['€10.00', '£30.00']);
    // the first page holds nothing in pounds: the next one is asked without a press
    rows.pages.addAll([
      _page([_sale(1000, currency: 'EUR')], next: 100),
      _page([_sale(1000), _sale(2000)], next: 200),
    ]);
    final pounds = find.descendant(of: _key('bi-currency-GBP'), matching: _key('bi-session-rows-$sessionsValueKpiId'));
    await _tap(tester, pounds);
    expect([for (final a in rows.asked) a.after], [null, 100]);
    expect(rows.asked.first.from, DateTime(2026, 6, 29));
    expect(rows.asked.first.to, DateTime(2026, 7, 6));
    expect(find.text('£10.00'), findsOneWidget);
    expect(find.text('£20.00'), findsOneWidget);
    expect(_key('session-row-2'), findsNothing, reason: 'the euros are of the other figure');
  });

  testWidgets('without the finances there is no amount and no request', (tester) async {
    await _pump(tester, server, rows, rights: _all.difference({WorkspacePermission.viewFinances}));
    expect(_key('bi-forbidden'), findsNWidgets(3));
    expect(_key('bi-value'), findsNothing);
    expect(server.asked, isEmpty);
    expect(
      visibleBiModules({WorkspaceFeature.workspaceOverview, WorkspaceFeature.sessions}, {
        WorkspacePermission.viewAnalytics,
        WorkspacePermission.viewRoster,
      }).where((m) => _three.contains(m.id)),
      isEmpty,
    );
  });

  testWidgets('without the personal data: no cut by teacher, and words in place of the rows of the worth', (tester) async {
    final rights = _all.difference({WorkspacePermission.viewPersonalData});
    await _pump(tester, server, rows, ids: const [sessionsValueKpiId], rights: rights);
    await _open(tester, sessionsValueKpiId);
    expect(_key('session-rows-forbidden'), findsOneWidget);
    expect(rows.asked, isEmpty);
    server.asked.clear();
    await _pump(tester, server, rows, ids: const [salesInvoicedKpiId], rights: rights,
        query: const {'grain': 'week', 'at': '2026-W27', 'by': 'practitioner'});
    expect(_key('bi-forbidden'), findsOneWidget);
    expect(server.asked, isEmpty);
  });

  testWidgets('a cut by teacher names the others and what is of no single one, and a row opens its own rows', (tester) async {
    server
      ..overlap = true
      ..currencies = [
        _currency('GBP', 100, 200, 300, parts: [
          {'key': 'ana', 'name': 'Ana', ..._amounts(60, 60, 60)},
          {'key': 'others', 'name': '', ..._amounts(90, 90, 90)},
          {'key': 'not_allocated', 'name': '', ..._amounts(10, 10, 10)},
        ]),
      ];
    await _pump(tester, server, rows, ids: const [salesReceivedKpiId],
        query: const {'grain': 'week', 'at': '2026-W27', 'by': 'practitioner'});
    expect(find.text('Of no single one'), findsOneWidget);
    expect(find.text('Figures of a few customers are not shown one by one.'), findsOneWidget);
    expect(_key('bi-sessions-two'), findsOneWidget);
    rows.pages.add(_page(const [], withheld: true));
    // from the keyboard: the row takes the focus and opens
    Focus.of(tester.element(find.text('Ana'))).requestFocus();
    await tester.pump();
    await _enter(tester);
    expect(rows.asked.single.filter, (by: 'practitioner', value: 'ana'));
    expect(_key('session-rows-withheld'), findsOneWidget);
    expect(_key('session-row-0'), findsNothing);
  });

  testWidgets('in the chart a group and the whole open their rows as in the table, by press, by keyboard and by voice', (tester) async {
    final semantics = tester.ensureSemantics();
    server.currencies = [
      _currency('GBP', 100, 200, 300, parts: [{'key': 'y', 'name': 'Yoga', ..._amounts(60, 60, 60)}]),
    ];
    await _pump(tester, server, rows, ids: const [salesReceivedKpiId], width: 390, text: 2,
        query: const {'grain': 'week', 'at': '2026-W27', 'by': 'service', 'view': 'chart'});
    rows.pages.addAll([for (var i = 0; i < 3; i++) _page([_sale(60)])]);
    final group = _key('bi-row-open-y');
    expect(tester.getSize(group).height, greaterThanOrEqualTo(kMinInteractiveDimension));
    await _tap(tester, _key('bi-chart-y'));
    expect(rows.asked.single.filter, (by: 'service', value: 'y'));
    expect(_key('session-row-0'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    Focus.of(tester.element(_key('bi-chart-total'))).requestFocus();
    await tester.pump();
    await _enter(tester);
    expect(rows.asked, hasLength(2));
    expect(rows.asked.last.filter, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final spoken = find.semantics.byLabel(RegExp('^Yoga, £0.60'));
    final said = spoken.evaluate().single.getSemanticsData();
    expect(said.flagsCollection.isButton, isTrue);
    expect(said.hasAction(SemanticsAction.tap), isTrue);
    tester.semantics.tap(spoken);
    await tester.pumpAndSettle();
    expect(rows.asked.last.filter, (by: 'service', value: 'y'));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('in the chart a group beside another filter opens nothing', (tester) async {
    await _pump(tester, server, rows, ids: const [fillRateKpiId], filter: (by: 'hour', value: '9'),
        query: const {'grain': 'week', 'at': '2026-W27', 'by': 'service', 'view': 'chart'});
    expect(_key('bi-chart-y'), findsOneWidget);
    expect(_key('bi-row-open-y'), findsNothing);
    expect(_key('bi-rows-one-filter'), findsOneWidget);
  });

  testWidgets('a failure offers Try again, a failed next page keeps the rows, and a class opens', (tester) async {
    await _pump(tester, server, rows, ids: const [sessionsValueKpiId]);
    rows.pages.addAll([
      (_) => Exception('down'),
      _page([_sale(100, session: 'c1'), _sale(200)], next: 2),
      (_) => Exception('down'),
      _page([_sale(300, session: 'c3')]),
    ]);
    await _open(tester, sessionsValueKpiId);
    expect(_key('session-rows-none'), findsNothing);
    await _tap(tester, _key('session-rows-retry'));
    expect(_key('session-row-1'), findsOneWidget);
    await _tap(tester, _key('session-rows-more'));
    expect(_key('session-row-1'), findsOneWidget, reason: 'the rows before it stay');
    await _tap(tester, _key('session-rows-more-retry'));
    expect(_key('session-row-2'), findsOneWidget);
    expect([for (final a in rows.asked) a.after], [null, null, 2, 2]);
    ListTile tile(int i) =>
        tester.widget(find.descendant(of: _key('session-row-$i'), matching: find.byType(ListTile)));
    expect(tile(1).onTap, isNull, reason: 'of no single class');
    await _tap(tester, _key('session-row-0'));
    expect(find.text('class c1'), findsOneWidget);
  });

  for (final (width, filmed) in const [(390.0, false), (1440.0, false), (390.0, true), (1440.0, true)]) {
    testWidgets('the fee of a class stands once beside its worth at ${width.toInt()} px${filmed ? ', filmed' : ''}', (tester) async {
      server.currencies = [_currency('GBP', 8000, 8000, 14900)];
      await _pump(tester, server, rows, ids: const [sessionsValueKpiId], width: width, rights: _feeRights, features: _feesOn,
          film: recordingSwitch(start: filmed));
      expect([for (final t in tester.widgetList<Text>(_key('bi-value'))) t.data], ['£149.00'], reason: 'nothing is taken off');
      rows.pages.addAll([
        _page([_sale(8000, session: 'c1', kind: 'place'), _sale(6900, session: 'c1'), _sale(500, session: 'c2'), _sale(300)]),
        _page([_class('c1', fee: 8940), _class('c2')]),
      ]);
      await _open(tester, sessionsValueKpiId);
      expect(find.text('Fee of the class: £89.40'), findsOneWidget);
      expect(find.textContaining('Fee of the class'), findsOneWidget, reason: 'the other class has none');
      double top(String key) => tester.getTopLeft(_key(key)).dy;
      expect(top('session-row-1') < top('session-row-fee-c1') && top('session-row-fee-c1') < top('session-row-2'), isTrue);
      expect(find.text('£80.00'), findsOneWidget);
      expect(find.text('£69.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without a right or a function the fee asks for, and for another amount, no fee is asked for', (tester) async {
    for (final (rights, features, id) in [
      (_all, _feesOn, sessionsValueKpiId),
      (_feeRights, const {..._classesOn, WorkspaceFeature.purchases}, sessionsValueKpiId),
      (_feeRights, const {..._classesOn, WorkspaceFeature.sessionFreelanceFees}, sessionsValueKpiId),
      (_feeRights, _feesOn, salesReceivedKpiId),
    ]) {
      rows = _Rows()..pages.add(_page([_sale(8000, session: 'c1')]));
      await _pump(tester, server, rows, ids: [id], rights: rights, features: features);
      await _open(tester, id);
      expect(_key('session-row-0'), findsOneWidget);
      expect(find.textContaining('Fee of the class'), findsNothing);
      expect([for (final a in rows.asked) a.metricId], [id]);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a server that knows no fee, or withholds the classes, leaves the worth as it is', (tester) async {
    for (final answer in <Object Function(String)>[
      _page([_class('c1')]),
      _page(const [], withheld: true),
    ]) {
      rows = _Rows()..pages.addAll([_page([_sale(8000, session: 'c1')]), answer]);
      await _pump(tester, server, rows, ids: const [sessionsValueKpiId], rights: _feeRights, features: _feesOn);
      await _open(tester, sessionsValueKpiId);
      expect(_key('session-row-0'), findsOneWidget);
      expect(find.textContaining('Fee of the class'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the fee follows its class over the pages, and one that could not be read is asked for again', (tester) async {
    await _pump(tester, server, rows, ids: const [sessionsValueKpiId], rights: _feeRights, features: _feesOn,
        filter: (by: 'service', value: 'y'));
    const cursor = {'starts_at': '2026-07-01T09:00:00Z', 'id': 'c1'};
    final second = _sale(6900, session: 'c1');
    final other = {..._sale(500, session: 'c2'), 'at': '2026-07-02T09:00:00Z'};
    rows.pages.addAll([
      _page([_sale(8000, session: 'c1')], next: 1),
      (_) => Exception('down'),
      _page([_sale(8000, session: 'c1')], next: 1),
      _page([_class('c1', fee: 8940)], next: cursor),
      _page([_class('c2', fee: 1500, currency: 'EUR', at: '2026-07-02T09:00:00Z')]),
      _page([second, other]),
    ]);
    await _open(tester, sessionsValueKpiId);
    expect(_key('session-row-0'), findsNothing, reason: 'a fee that could not be read is said, not left out');
    await _tap(tester, _key('session-rows-retry'));
    expect(find.text('Fee of the class: £89.40'), findsOneWidget);
    await _tap(tester, _key('session-rows-more'));
    expect(find.text('Fee of the class: £89.40'), findsOneWidget);
    expect(find.text('Fee of the class: €15.00'), findsOneWidget, reason: 'in its own currency');
    double top(String key) => tester.getTopLeft(_key(key)).dy;
    expect(top('session-row-1') < top('session-row-fee-c1') && top('session-row-fee-c1') < top('session-row-2'), isTrue);
    expect([for (final a in rows.asked) (a.metricId, a.after)], [
      (sessionsValueKpiId, null), (fillRateKpiId, null), (sessionsValueKpiId, null), (fillRateKpiId, null),
      (fillRateKpiId, cursor), (sessionsValueKpiId, 1), //
    ]);
    expect({for (final a in rows.asked) a.filter}, {(by: 'service', value: 'y')});
  });

  testWidgets('the figure of the classes opens its classes from the keyboard, page after page', (tester) async {
    Map<String, Object?> held(String id, int offered, int taken) => {
      'session_id': id, 'starts_at': '2026-07-01T09:00:00Z', 'service': 'Yoga', 'room': 'Blue room', //
      'offered': offered, 'taken': taken, 'came': taken, 'not_come': 0, 'attendance_open': 0,
      'late_cancellations': 0, 'waiting': 0, 'teachers': [{'id': 'a', 'name': 'Ana'}], 'teachers_withheld': true,
    };
    const cursor = {'starts_at': '2026-07-01T09:00:00Z', 'id': 'c1'};
    rows.pages.addAll([_page([held('c1', 12, 9)], next: cursor), _page([held('c2', 40, 30)])]);
    await _pump(tester, server, rows, ids: const [fillRateKpiId]);
    Focus.of(tester.element(_key('bi-value'))).requestFocus();
    await tester.pump();
    await _enter(tester);
    expect(find.text('9 of 12 places taken · Blue room · Ana · Others'), findsOneWidget);
    await _tap(tester, _key('session-rows-more'));
    expect(find.textContaining('30 of 40 places taken'), findsOneWidget);
    expect(rows.asked.last.after, cursor);
    expect(_key('session-rows-more'), findsNothing);
    Focus.of(tester.element(find.textContaining('9 of 12'))).requestFocus();
    await tester.pump();
    await _enter(tester);
    expect(find.text('class c1'), findsOneWidget);
  });

  testWidgets('narrowed to one hour, the amounts, their evolution and their rows are asked for that hour', (tester) async {
    await _pump(tester, server, rows, filter: (by: 'hour', value: '9'));
    expect({for (final a in server.asked) for (final r in a) (r.sessions!.filterBy?.name, r.sessions!.filterValue)}, {
      ('hour', '9'),
    });
    rows.pages.add(_page([_sale(100)]));
    await _open(tester, salesReceivedKpiId);
    expect(rows.asked.single.filter, (by: 'hour', value: '9'));
  });

  testWidgets('beside another filter a group opens nothing and says why, the figure keeps the filter', (tester) async {
    await _pump(tester, server, rows, ids: const [fillRateKpiId], filter: (by: 'hour', value: '9'),
        query: const {'grain': 'week', 'at': '2026-W27', 'by': 'service'});
    expect(_key('bi-row-open-y'), findsNothing);
    expect(_key('bi-rows-one-filter'), findsOneWidget);
    rows.pages.add(_page(const []));
    await _open(tester, fillRateKpiId);
    expect(rows.asked.single.filter, (by: 'hour', value: '9'));
    expect(_key('session-rows-none'), findsOneWidget);
  });

  testWidgets('nothing sold and "not here yet" are words, never 0 and never an error', (tester) async {
    server
      ..currencies = []
      ..reasons = ['nothing_sold'];
    await _pump(tester, server, rows, ids: const [salesInvoicedKpiId]);
    expect(find.text('—'), findsWidgets);
    expect(find.textContaining('0.00'), findsNothing);
    expect(find.text('Nothing was sold or used in this period.'), findsOneWidget);
    server.absent = true;
    await _pump(tester, server, rows, ids: const [salesInvoicedKpiId], query: const {'grain': 'week', 'at': '2026-W26'});
    expect(_key('bi-not-here'), findsOneWidget);
    expect(_key('bi-retry'), findsNothing);
  });

  testWidgets('one press of Refresh asks for the figure and for its evolution, once each', (tester) async {
    await _pump(tester, server, rows);
    server.asked.clear();
    server.currencies = [_currency('GBP', 80000, 66000, 40000)];
    await _tap(tester, _key('bi-refresh').first);
    expect([for (final a in server.asked) a.length]..sort(), [1, greaterThan(1)]);
    expect(find.text('£800.00'), findsWidgets);
  });

  test('the parts of the rows of the classes add up to the five figures', () {
    Map<String, Object?> held(int offered, int taken, int came, int notCome, int late, int waiting) => {
      'session_id': 's', 'starts_at': '2026-07-01T09:00:00Z', 'ends_at': '2026-07-01T10:00:00Z', 'service_id': 'y', //
      'service': 'Yoga', 'room_id': null, 'room': '', 'offered': offered, 'taken': taken, 'came': came,
      'not_come': notCome, 'attendance_open': 0, 'late_cancellations': late, 'waiting': waiting,
    };
    final page = sessionRowsFromJson({
      'rows': [held(12, 9, 8, 1, 0, 0), held(10, 8, 7, 1, 0, 3), held(30, 22, 21, 0, 1, 0)],
      'next': {'starts_at': '2026-07-01T09:00:00Z', 'id': 's'},
      'withheld': false,
    }, fillRateKpiId);
    ({int above, int below}) sum(String id) => page.rows.cast<SessionHeldRow>().map((r) => r.partOf(id)).reduce(
      (a, b) => (above: a.above + b.above, below: a.below + b.below),
    );
    expect(sum(fillRateKpiId), (above: 39, below: 52));
    expect(sum(attendanceKpiId), (above: 36, below: 38));
    expect(sum(noShowsKpiId).above, 2);
    expect(sum(lateCancellationsKpiId).above, 1);
    expect(sum(waitingLengthKpiId).above, 3);
    expect(() => sessionRowsFromJson({'rows': [held(1, 1, 1, 0, 0, 0)..remove('taken')]}, fillRateKpiId), throwsException);
  });
}

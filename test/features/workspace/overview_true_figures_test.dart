// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the Overview that count what they say: memberships beside the people, the bank accounts of one currency
// added without the transfers between them, the places booked in the coming days and the passes that end soon. On a
// phone, a tablet and a desk; with doubled text; in German; and with a read that fails, which is never 0.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/data/supabase_overview_kpi_repository.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/kpi_bank.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/bi_bank_reader.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/overview_more.dart';
import '../../helpers/pump_app.dart';

const _computed = '2026-05-15T10:00:00Z';

/// The answers of the server, by figure; each may be replaced.
Map<String, Map<String, Object?>> _answers() => {
  activeMembershipsKpiId: {'kpi': activeMembershipsKpiId, 'version': 2, 'value': 1, 'count': 1, 'people': 5},
  classPlacesKpiId: {'kpi': classPlacesKpiId, 'version': 1, 'value': 14, 'count': 6, 'places': 48, 'days': 7},
  passesEndingKpiId: {
    'kpi': passesEndingKpiId, 'version': 1, 'value': 3, 'count': 3, 'max_sessions': 2, 'max_days': 14, //
  },
};

/// Answers [answers]; the reads of [failing] fail until they are taken out of it.
class _Overview implements OverviewKpiRepository {
  _Overview(this.answers, {this.failing = const {}});

  final Map<String, Map<String, Object?>> answers;
  Set<String> failing;
  final reads = <String>[];

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    reads.add(kpiId);
    if (failing.contains(kpiId)) throw const SocketException('offline');
    return overviewFigureFromJson({
      'value': 0, 'count': 0, 'currency': '', 'computed_at': _computed, //
      ...?answers[kpiId],
    });
  }
}

/// One account; [own] is what of it only moved between own accounts.
Map<String, Object?> _account(String name, {String currency = 'EUR', int inMinor = 0, int outMinor = 0, int own = 0, bool covers = true}) => {
  'account': name,
  'currency': currency,
  'first_day': '2026-05-01',
  'last_day': '2026-05-31',
  'covers_period': covers,
  'in_minor': '$inMinor',
  'out_minor': '$outMinor',
  'unexplained_in_minor': '0',
  'unexplained_out_minor': '0',
  'recorded_in_minor': '0',
  'set_aside_in_minor': '0',
  'set_aside_out_minor': '$own',
  'own_transfer_in_minor': '0',
  'own_transfer_out_minor': '$own',
  'lines': 1,
};

/// One currency's sum, as the server sends it.
Map<String, Object?> _sum(String currency, int accounts, int inMinor, int outMinor, {bool covers = true}) => {
  'currency': currency,
  'accounts': accounts,
  'covers_period': covers,
  'own_transfers_left_out': accounts > 1,
  'in_minor': '$inMinor',
  'out_minor': '$outMinor',
  'unexplained_in_minor': '0',
  'unexplained_out_minor': '0',
};

/// The whole answer; [sums] null is a server that does not add accounts.
Map<String, Object?> _bankAnswer(List<Map<String, Object?>> accounts, List<Map<String, Object?>>? sums) => {
  'kpi': 'cash.bank_movements',
  'version': 1,
  'from': '2026-05',
  'to': '2026-05',
  'accounts': accounts,
  'currencies': ?sums,
  'months': const <Object?>[],
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': _computed,
};

/// Two euro accounts: 405.00 in, 120.00 out, and 200.00 moved from one to the other.
Map<String, Object?> _twoEuro({bool sums = true}) => _bankAnswer(
  [
    _account('Main', inMinor: 40500, outMinor: 32000, own: 20000),
    {..._account('Savings', inMinor: 20000), 'set_aside_in_minor': '20000', 'own_transfer_in_minor': '20000'},
  ],
  sums ? [_sum('EUR', 2, 40500, 12000)] : null,
);

class _Bank implements BankKpiRepository {
  _Bank(this.answer);

  final Map<String, Object?> answer;

  @override
  Future<BankMovementsKpi> movements(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      bankMovementsFromJson(answer);
}

const _features = {
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.invoiceCreditNotes,
  WorkspaceFeature.workspaceOverview,
  WorkspaceFeature.sessions,
  WorkspaceFeature.sessionPasses,
  WorkspaceFeature.bankImport,
};
const _rights = {
  WorkspacePermission.viewAnalytics,
  WorkspacePermission.viewFinances,
  WorkspacePermission.viewRoster,
  WorkspacePermission.manageServices,
};

/// The Overview of a business that gives classes, [width] wide.
Future<_Overview> _open(
  WidgetTester tester, {
  double width = 1440,
  Locale locale = const Locale('en'),
  double textScale = 1,
  Map<String, Map<String, Object?>>? answers,
  Set<String> failing = const {},
  Map<String, Object?>? bank,
  Set<WorkspacePermission> rights = _rights,
}) async {
  final overview = _Overview(answers ?? _answers(), failing: failing);
  await pumpApp(
    tester,
    const WorkspaceOverviewScreen(),
    size: Size(width, 6000),
    locale: locale,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), clock: FixedClock(kTestNow)),
      enabledFeaturesSyncProvider.overrideWithValue(_features),
      myPermissionsProvider.overrideWithValue(rights),
      attentionProvider.overrideWith((ref) async => const []),
      overviewKpiRepositoryProvider.overrideWithValue(overview),
      bankKpiRepositoryProvider.overrideWithValue(_Bank(bank ?? _twoEuro())),
    ],
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await openMoreFigures(tester);
  return overview;
}

/// Lets a failed read run out of the retries the scope makes by itself; only then is it said to have failed.
Future<void> _untilFailed(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(seconds: 7));
  }
}

Finder _tile(String id) => find.byKey(ValueKey('overview-tile-$id'));

/// What the tile of [id] says as its figure.
String _figure(WidgetTester tester, String id) =>
    tester.widget<Text>(find.byKey(ValueKey('overview-value-$id'))).data!;

Finder _on(String id, String words) => find.descendant(of: _tile(id), matching: find.text(words));

void main() {
  for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('$width px, text times $scale: every figure says what it counts', (tester) async {
      await _open(tester, width: width, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(_figure(tester, activeMembershipsKpiId), '1');
      expect(_on(activeMembershipsKpiId, '5 people'), findsOneWidget);
      expect(_figure(tester, classPlacesKpiId), '14 of 48');
      expect(_on(classPlacesKpiId, 'Places booked, next 7 days'), findsOneWidget);
      expect(_figure(tester, passesEndingKpiId), '3');
      expect(_on(passesEndingKpiId, 'At most 2 classes or 14 days left'), findsOneWidget);
      expect(_figure(tester, bankInflowsKpiId), contains('405.00'));
      expect(_figure(tester, bankOutflowsKpiId), contains('120.00'));
      expect(_on(bankInflowsKpiId, '2 accounts, own transfers left out'), findsOneWidget);
    });
  }

  testWidgets('in German', (tester) async {
    await _open(tester, width: 390, locale: const Locale('de'));
    expect(tester.takeException(), isNull);
    expect(_on(activeMembershipsKpiId, '5 Personen'), findsOneWidget);
    expect(_figure(tester, classPlacesKpiId), '14 von 48');
    expect(_on(classPlacesKpiId, 'Gebuchte Plätze, nächste 7 Tage'), findsOneWidget);
    expect(_on(bankInflowsKpiId, '2 Konten, eigene Überträge ausgelassen'), findsOneWidget);
  });

  testWidgets('a read that failed says so with its retry, never 0; the retry reads it again', (tester) async {
    final server = await _open(tester, failing: {classPlacesKpiId, activeMembershipsKpiId});
    expect(_figure(tester, classPlacesKpiId), isNot('0'), reason: 'while it is read again');
    await _untilFailed(tester);
    for (final id in [classPlacesKpiId, activeMembershipsKpiId]) {
      expect(_figure(tester, id), 'Could not be read');
      expect(_on(id, 'Try again'), findsOneWidget);
    }
    expect(_figure(tester, passesEndingKpiId), '3', reason: 'one failure costs no other tile');
    server.failing = const {};
    await tester.tap(_on(classPlacesKpiId, 'Try again'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_figure(tester, classPlacesKpiId), '14 of 48');
    expect(_on(classPlacesKpiId, 'Try again'), findsNothing);
  });

  testWidgets('without the right of a list its figure is not there', (tester) async {
    await _open(tester, rights: {WorkspacePermission.viewAnalytics});
    expect(_tile(classPlacesKpiId), findsNothing);
    expect(_tile(passesEndingKpiId), findsNothing);
    expect(_tile(activeMembershipsKpiId), findsOneWidget);
  });

  testWidgets('a server that still counts people: the memberships are not available, the people are', (tester) async {
    final old = _answers()..[activeMembershipsKpiId] = {'kpi': activeMembershipsKpiId, 'version': 1, 'value': 5, 'count': 5};
    await _open(tester, answers: old, bank: _twoEuro(sums: false));
    expect(_figure(tester, activeMembershipsKpiId), 'Not available');
    expect(_on(activeMembershipsKpiId, '5 people'), findsOneWidget);
    expect(_figure(tester, bankInflowsKpiId), 'Not available', reason: 'its own transfers cannot be told apart');
  });

  testWidgets('two currencies are two lines, and days without a statement are said', (tester) async {
    await _open(
      tester,
      bank: _bankAnswer(
        [_account('Main', inMinor: 40500), _account('Zurich', currency: 'CHF', inMinor: 9000, covers: false)],
        [_sum('CHF', 1, 9000, 0, covers: false), _sum('EUR', 1, 40500, 0)],
      ),
    );
    final lines = _figure(tester, bankInflowsKpiId).split('\n');
    expect(lines, hasLength(2));
    expect(lines.first, contains('90.00'));
    expect(lines.last, contains('405.00'));
    expect(_on(bankInflowsKpiId, 'Partial: some days have no statement'), findsOneWidget);
  });

  test('one account keeps its transfers, on either server', () {
    for (final sums in [null, [_sum('EUR', 1, 0, 32000)]]) {
      final k = bankMovementsFromJson(_bankAnswer([_account('Main', outMinor: 32000, own: 20000)], sums));
      expect(bankMeasure(k, bankOutflowsKpiId).numerator, 32000);
      expect(k.single!.ownTransfersLeftOut, isFalse);
    }
  });

  test('the rows of added accounts add up to the total', () {
    final k = bankMovementsFromJson(_twoEuro());
    final rows = bankRows(k, bankOutflowsKpiId);
    expect(rows.fold<num>(0, (s, r) => s + r.current.numerator), bankMeasure(k, bankOutflowsKpiId).numerator);
  });

  test('the Demo adds accounts by the same rule', () {
    final day = DateTime.utc(2026, 5, 10);
    BankAccountMovements account(String name, List<BankLineFigure> lines) => bankAccountOf(
      account: name,
      currency: 'EUR',
      periods: [(from: DateTime.utc(2026, 5), to: DateTime.utc(2026, 5, 31))],
      lines: lines,
      start: DateTime.utc(2026, 5),
      end: DateTime.utc(2026, 5, 31),
    );
    final k = bankMovementsOver('2026-05', '2026-05', [
      account('Main', [
        (booking: day, amount: 40500, left: 0, status: 'matched', ownTransfer: false, ownMoney: 0),
        (booking: day, amount: -12000, left: 0, status: 'set_aside', ownTransfer: false, ownMoney: 0),
        (booking: day, amount: -20000, left: 0, status: 'set_aside', ownTransfer: true, ownMoney: 0),
      ]),
      account('Savings', [(booking: day, amount: 20000, left: 0, status: 'set_aside', ownTransfer: true, ownMoney: 0)]),
    ], DateTime.utc(2026, 6, 2));
    expect((k.single!.inMinor, k.single!.outMinor), (40500, 12000));
  });

  test('a card saved when the memberships counted people still opens', () {
    final saved = BiViewDefinition.fromJson({
      'v': 1,
      'query': <String, Object?>{},
      'cards': [activeMembershipsKpiId],
      'metrics': {activeMembershipsKpiId: 1},
    });
    final check = checkView(saved, {activeMembershipsKpiId});
    expect(check.unavailableCards, isEmpty);
    expect(check.incompatibleCards, isEmpty);
    expect(check.query!.cards, [activeMembershipsKpiId]);
  });

  // What the server refuses, by its code: none of these is a failure that is worth a retry.
  for (final (what, code, matcher) in [
    ('no right', PgCode.insufficientPrivilege, isA<KpiForbidden>()),
    ('the function switched off', DkCode.dkn01, isA<KpiForbidden>()),
    ('a server without the figure', PgCode.pgrstFunctionNotFound, isA<KpiUnavailable>()),
  ]) {
    test('$what is told apart from a failed read', () async {
      final client = SupabaseClient(
        'http://localhost',
        'key',
        httpClient: MockClient(
          (r) async => http.Response('{"code": "$code", "message": "no"}', 400, request: r, headers: {
            'content-type': 'application/json',
          }),
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        SupabaseOverviewKpiRepository(client).figure('ws', classPlacesKpiId, fromMonth: '2026-05', toMonth: '2026-05'),
        throwsA(matcher),
      );
    });
  }
}

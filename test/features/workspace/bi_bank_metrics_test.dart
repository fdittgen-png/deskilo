// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5206 — the bank figures on the analytics page: what entered and left an
// account and what is still unexplained, read once per workspace and months
// from `kpi_bank_movements`, by the bank's booking day. The March fixture of
// pgTAP 861 shows its four amounts and says its date basis and coverage in
// words; two accounts of a server that does not add them have no sum, an inexact amount is unknown, and the
// cards exist only with bankImport and the finance rights.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_bank.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_how_counted.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/bi_bank_reader.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _ids = [bankInflowsKpiId, bankOutflowsKpiId, bankUnallocatedKpiId];

Map<String, Object?> _account({
  String account = 'FR7630006000011234567890189',
  String currency = 'EUR',
  Object inMinor = '62000',
  String outMinor = '9200',
}) => {
  'account': account,
  'currency': currency,
  'first_day': '2026-03-01',
  'last_day': '2026-04-30',
  'covers_period': true,
  'in_minor': inMinor,
  'out_minor': outMinor,
  'unexplained_in_minor': '12000',
  'unexplained_out_minor': '1200',
  'recorded_in_minor': '0',
  'set_aside_in_minor': '0',
  'set_aside_out_minor': '0',
  'lines': 4,
};

Map<String, Object?> _row(List<Map<String, Object?>> accounts) => {
  'kpi': 'cash.bank_movements',
  'version': 1,
  'from': '2026-03',
  'to': '2026-03',
  'accounts': accounts,
  'months': const [],
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': '2026-04-02T10:00:00Z',
};

class _Bank implements BankKpiRepository {
  _Bank(this.answer);

  final Map<String, Object?> answer;
  final calls = <(String, String)>[];

  @override
  Future<BankMovementsKpi> movements(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    calls.add((fromMonth, toMonth));
    return bankMovementsFromJson(answer);
  }
}

void main() {
  test('the three cards are Treasury\'s, behind bankImport and the finance '
      'rights, and open the statements', () {
    const rights = {
      WorkspacePermission.viewAnalytics,
      WorkspacePermission.viewFinances,
    };
    final shown = visibleBiModules({WorkspaceFeature.bankImport}, rights);
    for (final id in _ids) {
      final m = shown.firstWhere((m) => m.id == id);
      expect(m.area, BiArea.treasury);
      expect(m.drill?.route, '/money/bank');
      expect(m.metric.dateBasis, KpiDateBasis.bankBookingDate);
      expect(biModuleViews.containsKey(id), isTrue, reason: id);
    }
    expect(
      visibleBiModules(const {}, rights).map((m) => m.id),
      isNot(contains(bankInflowsKpiId)),
    );
    expect(
      visibleBiModules(
        {WorkspaceFeature.bankImport},
        {WorkspacePermission.viewAnalytics},
      ).map((m) => m.id),
      isNot(contains(bankInflowsKpiId)),
    );
  });

  test('a server that does not add the accounts: the figure is unknown and each '
      'account is its own row, in the order the server gives', () {
    final k = bankMovementsFromJson(
      _row([
        _account(),
        _account(account: 'DE89370400440532013000', inMinor: '10000'),
      ]),
    );
    final m = bankMeasure(k, bankInflowsKpiId);
    expect(m.unknown, isTrue);
    expect(m.reasons, contains('several_accounts'));
    expect(
      [
        for (final r in bankRows(k, bankInflowsKpiId))
          (r.key, r.current.numerator),
      ],
      [
        ('FR7630006000011234567890189', 62000),
        ('DE89370400440532013000', 10000),
      ],
    );
    final mixed = bankMovementsFromJson(
      _row([
        _account(),
        _account(account: 'CH9300762011623852957', currency: 'CHF'),
      ]),
    );
    expect(
      bankRows(mixed, bankInflowsKpiId),
      isEmpty,
      reason: 'two currencies share no column',
    );
  });

  test('an amount that cannot travel exactly is unknown, never 0', () {
    final k = bankMovementsFromJson(_row([_account(inMinor: '12.5')]));
    expect(k.accounts, isEmpty);
    expect(k.quality, contains(KpiQuality.unavailable));
    expect(k.reasons, contains('amount_not_exact'));
    expect(bankMeasure(k, bankInflowsKpiId).unknown, isTrue);
  });

  testWidgets('March: the four amounts, by the bank\'s booking day, with the '
      'days the statements cover', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final bank = _Bank(_row([_account()]));
    const query = BiQueryContext(
      period: BiPeriodRef.fixed(BiPeriod(BiGrain.month, 2026, 3)),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(clock: FixedClock(DateTime(2026, 4, 2, 12))),
          bankKpiRepositoryProvider.overrideWithValue(bank),
          myPermissionsProvider.overrideWithValue({
            WorkspacePermission.viewAnalytics,
            WorkspacePermission.viewFinances,
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ListView(
              children: [
                for (final id in _ids)
                  BiModuleSection(
                    module: biModules.firstWhere((m) => m.id == id),
                    query: query,
                  ),
                BiHowCounted(
                  workspaceId: 'ws-1',
                  modules: [for (final id in _ids) biModules.firstWhere((m) => m.id == id)],
                  query: query,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String value(String id) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('bi-module-$id')),
            matching: find.byKey(const ValueKey('bi-value')),
          ),
        )
        .data!;
    expect(value(bankInflowsKpiId), '€620.00');
    expect(value(bankOutflowsKpiId), '€92.00');
    expect(value(bankUnallocatedKpiId), '€132.00');
    expect(find.text('€120.00 in, €12.00 out'), findsOneWidget);
    expect(find.text('€120.00 of it not yet explained'), findsOneWidget);
    expect(find.text('€12.00 of it not yet explained'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bi-how-counted')));
    await tester.pump();
    expect(
      find.textContaining("by the bank's booking day", findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'FR7630006000011234567890189: the statements cover Mar 1, 2026 to '
        'Apr 30, 2026.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(bank.calls, contains(('2026-03', '2026-03')));
    expect(
      bank.calls.every((c) => c.$1 == c.$2),
      isTrue,
      reason: 'one read per month, shared by the three cards',
    );
  });

  test('the Demo reads its lines by the server\'s rule: the March fixture of '
      'pgTAP 861', () {
    final march = DateTime.utc(2026, 3, 15);
    final a = bankAccountOf(
      account: 'FR7630006000011234567890189',
      currency: 'EUR',
      periods: [(from: DateTime.utc(2026, 3), to: DateTime.utc(2026, 3, 31))],
      lines: [
        (booking: march, amount: 50000, left: 0, status: 'matched', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: 12000, left: 12000, status: 'open', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: -8000, left: 0, status: 'reconciled', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: -1200, left: 1200, status: 'open', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: -8000, left: 8000, status: 'duplicate', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: 4000, left: 0, status: 'recorded', ownTransfer: false, ownMoney: 0),
        (booking: march, amount: -500, left: 500, status: 'set_aside', ownTransfer: false, ownMoney: 0),
        (
          booking: DateTime.utc(2026, 4, 2),
          amount: 3000,
          left: 3000,
          status: 'review',
          ownTransfer: false,
          ownMoney: 0,
        ),
      ],
      start: DateTime.utc(2026, 3),
      end: DateTime.utc(2026, 3, 31),
    );
    expect(
      (a.inMinor, a.outMinor, a.unexplainedInMinor, a.unexplainedOutMinor),
      (66000, 9700, 12000, 1200),
    );
    expect((a.recordedInMinor, a.setAsideOutMinor, a.lines), (4000, 500, 6));
    expect(a.coversPeriod, isTrue);
  });

  test('the owner\'s own money is in no figure and is named beside it, as the server and the Demo read it', () {
    final day = DateTime.utc(2026, 3, 15);
    final a = bankAccountOf(
      account: 'FR7630006000011234567890189',
      currency: 'EUR',
      periods: [(from: DateTime.utc(2026, 3), to: DateTime.utc(2026, 3, 31))],
      lines: [
        (booking: day, amount: 500000, left: 0, status: 'matched', ownTransfer: false, ownMoney: 500000),
        (booking: day, amount: -80000, left: 0, status: 'reconciled', ownTransfer: false, ownMoney: 80000),
        // one customer paid 20.00 of these 100.00, the owner put in the rest
        (booking: day, amount: 10000, left: 0, status: 'recorded', ownTransfer: false, ownMoney: 8000),
        (booking: day, amount: 62000, left: 0, status: 'matched', ownTransfer: false, ownMoney: 0),
      ],
      start: DateTime.utc(2026, 3),
      end: DateTime.utc(2026, 3, 31),
    );
    expect((a.inMinor, a.outMinor, a.ownMoneyInMinor, a.ownMoneyOutMinor), (64000, 0, 508000, 80000));
    expect((a.recordedInMinor, a.unexplainedMinor, a.lines), (2000, 0, 4));

    final served = bankMovementsFromJson(
      _row([
        {..._account(), 'own_money_in_minor': '500000', 'own_money_out_minor': '80000'},
      ]),
    ).accounts.single;
    expect((served.inMinor, served.ownMoneyInMinor, served.ownMoneyOutMinor), (62000, 500000, 80000));
    final older = bankMovementsFromJson(_row([_account()])).accounts.single;
    expect((older.ownMoneyInMinor, older.ownMoneyOutMinor), (0, 0));
  });

  test('a card says its own money apart, in on what came in and out on what went out', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final k = bankMovementsFromJson(
      _row([
        {..._account(), 'own_money_in_minor': '500000', 'own_money_out_minor': '80000'},
      ]),
    );
    List<String> said(String id) => biModuleViews[id]!.counted(bankMeasure(k, id), l10n, 'en');
    expect(said(bankInflowsKpiId), contains("€5,000.00 of the owner's own money, not counted here."));
    expect(said(bankOutflowsKpiId), contains("€800.00 of the owner's own money, not counted here."));
    expect(said(bankUnallocatedKpiId).join(), isNot(contains('own money')));
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the figures of the analysis are counted: one line at most under a figure, everything else once for the whole page
// under "How this is counted", closed until the reader opens it and a button for the keyboard and a screen reader.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_analysis.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_bank.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_dashboard_content.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/bi_bank_reader.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _bankCards = [bankInflowsKpiId, bankOutflowsKpiId, bankUnallocatedKpiId];

/// One account of March; [moved] went between the business's own accounts.
Map<String, Object?> _account(String account, {String moved = '0'}) => {
  'account': account,
  'currency': 'EUR',
  'first_day': '2026-03-01',
  'last_day': '2026-03-31',
  'covers_period': true,
  'in_minor': '40500',
  'out_minor': '12000',
  'unexplained_in_minor': '0',
  'unexplained_out_minor': '0',
  'recorded_in_minor': '700',
  'set_aside_in_minor': moved,
  'set_aside_out_minor': '0',
  'own_transfer_in_minor': moved,
  'own_transfer_out_minor': '0',
  'lines': 4,
};

/// The figures of two euro accounts, added by the server.
BankMovementsKpi _march(String from, String to) => bankMovementsFromJson({
  'kpi': 'cash.bank_movements',
  'version': 1,
  'from': from,
  'to': to,
  'accounts': [_account('Current account', moved: '5000'), _account('Savings')],
  'currencies': [
    {
      'currency': 'EUR',
      'accounts': 2,
      'covers_period': true,
      'own_transfers_left_out': true,
      'in_minor': '76000',
      'out_minor': '24000',
      'unexplained_in_minor': '0',
      'unexplained_out_minor': '0',
    },
  ],
  'months': const <Object?>[],
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': '2026-04-02T10:00:00Z',
});

/// The bank as the page asks it. [hold] keeps an answer back, [fail] refuses it.
class _Bank implements BankKpiRepository {
  Completer<void>? hold;
  bool fail = false;

  @override
  Future<BankMovementsKpi> movements(String workspaceId, {required String fromMonth, required String toMonth}) async {
    await hold?.future;
    if (fail) throw StateError('no answer');
    return _march(fromMonth, toMonth);
  }
}

/// Frames enough for a route and a read answered in memory.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 9; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The analysis page with [cards], over March 2026.
Future<_Bank> _open(WidgetTester tester, {List<String> cards = _bankCards, double width = 1200}) async {
  tester.view.physicalSize = Size(width, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final bank = _Bank();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.bankImport.name: true}),
          clock: FixedClock(DateTime(2026, 4, 2, 12)),
        ),
        platformIsWebProvider.overrideWithValue(true),
        webShellProvider.overrideWithValue(true),
        bankKpiRepositoryProvider.overrideWithValue(bank),
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  final query = BiQueryContext(
    period: const BiPeriodRef.fixed(BiPeriod(BiGrain.month, 2026, 3)),
    view: BiView.table,
    cards: cards,
  );
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(
    Uri(path: '/bi', queryParameters: {...query.toQuery(), 'saved': 'standard'}).toString(),
  );
  await _settle(tester);
  return bank;
}

final _button = find.byKey(const ValueKey('bi-how-counted'));
final _sentences = find.byKey(const ValueKey('bi-how-counted-lines'));

/// Asks the bank's figures of the server once more, as a change of the business's data does.
void _readAgain(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(_button)).invalidate(bankMovementsProvider);

/// Every line the opened section prints.
List<String> _lines(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.descendant(of: _sentences, matching: find.byType(Text)))) t.data!,
];

void main() {
  testWidgets('the three bank cards print each note once', (tester) async {
    await _open(tester);
    for (final id in _bankCards) {
      expect(find.byKey(ValueKey('bi-module-$id')), findsOneWidget);
    }
    expect(find.textContaining("by the bank's booking day"), findsNothing, reason: 'the method is closed');
    expect(find.textContaining('2 accounts, own transfers left out'), findsNWidgets(3), reason: 'one line a figure');

    await tester.tap(_button);
    await _settle(tester);
    for (final note in [
      "Dated by the bank's booking day",
      'Current account: the statements cover',
      'Savings: the statements cover',
    ]) {
      expect(find.textContaining(note), findsOneWidget, reason: note);
    }
    final lines = _lines(tester);
    expect(lines.toSet().length, lines.length, reason: 'no line twice');
    // what belongs to one figure stands under its name, after what they share
    final apart = lines.indexWhere((l) => l.contains("recorded as a customer's payment"));
    final name = lines.lastIndexWhere((l) => l == 'Into the bank', apart);
    expect(name, isNonNegative);
    expect(lines.indexWhere((l) => l.startsWith("Dated by the bank's booking day")), lessThan(name));
  });

  testWidgets('it is a button that says whether it is open, and works by keyboard', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(_button),
      isSemantics(label: 'How this is counted', isButton: true, hasExpandedState: true, isExpanded: false),
    );
    Focus.of(tester.element(find.descendant(of: _button, matching: find.byType(Row)))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_sentences, findsOneWidget);
    expect(tester.getSemantics(_button), isSemantics(isButton: true, hasExpandedState: true, isExpanded: true));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_sentences, findsNothing);
    semantics.dispose();
  });

  testWidgets('it stays open while the page reads again', (tester) async {
    final bank = await _open(tester);
    await tester.tap(_button);
    await _settle(tester);
    bank.hold = Completer<void>();
    _readAgain(tester);
    await _settle(tester);
    expect(find.byKey(const ValueKey('bi-value')), findsNothing, reason: 'the cards are being read');
    expect(_sentences, findsOneWidget, reason: 'open while they are read');
    bank.hold!.complete();
    await _settle(tester);
    expect(_sentences, findsOneWidget);
    expect(find.textContaining("Dated by the bank's booking day"), findsOneWidget);
  });

  testWidgets('a page whose figures all failed has nothing to explain, and has it again once they are read', (
    tester,
  ) async {
    final bank = await _open(tester, cards: const [bankInflowsKpiId]);
    bank.fail = true;
    _readAgain(tester);
    // longer than the read's own tries take
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 10));
    }
    expect(find.byKey(const ValueKey('bi-unavailable')), findsOneWidget);
    expect(_button, findsNothing);
    bank.fail = false;
    await tester.tap(find.byKey(const ValueKey('bi-retry')));
    await _settle(tester);
    expect(_button, findsOneWidget);
  });

  testWidgets('on a phone the opened section fits', (tester) async {
    await _open(tester, width: 390);
    await tester.tap(_button);
    await _settle(tester);
    expect(_sentences, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('every figure says which line stays under it and says none of its notes twice', () {
    final l10n = AppLocalizationsEn();
    // every reason that changes a figure's meaning at once: one stays, the others are counted among the rest
    const m = BiMeasure(
      numerator: 1,
      reasons: ['amount_not_exact', 'period_not_over', 'current_state', 'current_queue'],
    );
    for (final MapEntry(key: id, value: view) in biModuleViews.entries) {
      final note = view.note(m, l10n, 'en');
      final counted = view.counted(m, l10n, 'en');
      expect(counted, isNot(contains(note)), reason: id);
      expect(counted.toSet().length, counted.length, reason: id);
      if (note == l10n.biFinanceNotExact) expect(counted, contains(l10n.biFinancePartial), reason: id);
    }
  });

  test('the printed page keeps the line under the figure and the ones the page folds away', () {
    final l10n = AppLocalizationsEn();
    const march = BiPeriod(BiGrain.month, 2026, 3);
    final view = biModuleViews[bankInflowsKpiId]!;
    final measure = bankMeasure(_march('2026-03', '2026-03'), bankInflowsKpiId);
    final printed = biDashboardContent(
      module: biModules.firstWhere((m) => m.id == bankInflowsKpiId),
      view: view,
      result: BiResult(
        period: march,
        total: BiRow(key: 'total', label: null, current: measure),
        computedAt: DateTime.utc(2026, 4, 2),
        currency: 'EUR',
      ),
      series: const BiSeries([BiSeriesPoint(period: march)]),
      extras: const BiDashboardExtras(),
      l10n: l10n,
      locale: 'en',
      from: DateTime.utc(2026, 3),
      to: DateTime.utc(2026, 4),
      now: DateTime.utc(2026, 4, 2),
    ).notes;
    expect(printed.first, '2 accounts, own transfers left out');
    expect(printed, contains(l10n.biBankDateBasis));
    expect(printed, containsAll(view.counted(measure, l10n, 'en')));
  });
}

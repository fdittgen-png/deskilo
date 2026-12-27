// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A charge or a booking entered after the month was read reaches the open invoicing page, without a request for every
// change: the page asks again once, at most every half minute, and only while somebody looks at it.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The time of the test: a fixed morning, moved on by every pumped second.
class _PumpedClock implements Clock {
  _PumpedClock(this._tester) : _start = _tester.binding.clock.now();

  final WidgetTester _tester;
  final DateTime _start;

  @override
  DateTime now() => DateTime.utc(2026, 12, 10, 9).add(_tester.binding.clock.now().difference(_start));
}

/// Money whose month costs [cents] for everybody, and which counts the requests for it.
class _Money extends DemoMoney {
  int cents = 12000;
  int asked = 0;

  @override
  DemoInvoiceQueries get invoiceQueries => _queries;
  late final _queries = _Queries(this);
}

class _Queries extends DemoInvoiceQueries {
  _Queries(this._money) : super(_money);

  final _Money _money;

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    _money.asked++;
    return (
      bills: {
        for (final id in memberIds)
          id: (lines: [InvoiceLine(label: 'Desk', amountCents: _money.cents)], totalCents: _money.cents),
      },
      failed: const <String>{},
      left: const <LeftMonth>[],
    );
  }
}

/// Opens the invoicing page, with an empty page at `/other` to leave it for.
Future<(ProviderContainer, GoRouter)> _open(WidgetTester tester, _Money money) async {
  final router = GoRouter(
    initialLocation: '/invoices',
    routes: [
      GoRoute(
        path: '/invoices',
        builder: (_, _) => const InvoicingHomeScreen(more: [], isEu: true, showMemberNames: true),
      ),
      GoRoute(path: '/other', builder: (_, _) => const Scaffold(body: Text('other'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(1440, 1200),
    overrides: [
      ...standardTestOverrides(
        money: money,
        auth: FakeAuthRepository.signedIn(),
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: _PumpedClock(tester),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
    ],
  );
  await tester.pumpAndSettle();
  return (ProviderScope.containerOf(tester.element(find.byType(InvoicingHomeScreen))), router);
}

/// Tells the app that [table] changed, as the change feed and its own writes do.
void _change(ProviderContainer container, String table) {
  for (final p in container.read(invalidationLookupProvider)(table).providers) {
    container.invalidate(p);
  }
}

/// Lets [time] pass and everything it started answer.
Future<void> _pass(WidgetTester tester, Duration time) async {
  await tester.pump(time);
  await tester.pumpAndSettle();
}

/// What the month still to invoice comes to, as the page reads it.
int _toInvoice(ProviderContainer container) =>
    container.read(invoicingOverviewProvider).requireValue.toInvoice.fold(0, (sum, e) => sum + e.totalCents);

void main() {
  for (final table in ['ledger_entries', 'reservations']) {
    testWidgets('a change of $table reaches the open page, half a minute after its last request', (tester) async {
      final money = _Money();
      final (container, _) = await _open(tester, money);
      expect(money.asked, 1);
      final before = _toInvoice(container);
      expect(find.textContaining('120.00'), findsWidgets);

      money.cents = 15000;
      _change(container, table);
      await _pass(tester, const Duration(seconds: 5));
      expect(money.asked, 1, reason: 'asked five seconds ago');
      await _pass(tester, monthBillsRest);
      expect(money.asked, 2);
      expect(_toInvoice(container), before ~/ 12000 * 15000);
      expect(find.textContaining('150.00'), findsWidgets);
      expect(find.textContaining('120.00'), findsNothing);

      await _pass(tester, const Duration(minutes: 5));
      expect(money.asked, 2, reason: 'once for one change');
    });
  }

  testWidgets('a change every five seconds for two minutes: one request every half minute', (tester) async {
    final money = _Money();
    final (container, _) = await _open(tester, money);
    for (var i = 0; i < 24; i++) {
      _change(container, 'ledger_entries');
      await _pass(tester, const Duration(seconds: 5));
    }
    expect(money.asked, inInclusiveRange(4, 5));
  });

  testWidgets('a change while the page is closed asks for nothing, and for the month once when it is opened', (tester) async {
    final money = _Money();
    final (container, router) = await _open(tester, money);
    // The number in the menu goes on reading the overview while another page is open.
    container.listen(invoicingOverviewProvider, (_, _) {});
    router.go('/other');
    await tester.pumpAndSettle();
    money.cents = 15000;
    _change(container, 'reservations');
    await _pass(tester, const Duration(minutes: 5));
    expect(money.asked, 1);

    router.go('/invoices');
    await _pass(tester, const Duration(milliseconds: 1));
    expect(money.asked, 2);
    expect(find.textContaining('150.00'), findsWidgets);
    await _pass(tester, const Duration(minutes: 5));
    expect(money.asked, 2);
  });
}

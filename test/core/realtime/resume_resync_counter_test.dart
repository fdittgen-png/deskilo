// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3098 (PERF-1) — a focus change is not a resume. On web every alt-tab
// is `inactive → resumed`; each one resynced every mapped table and
// busted the plan cache. Counted on the demo fakes: a focus change costs
// nothing, a real absence past the workspace's threshold costs exactly
// one resync per target, and a short absence costs nothing.
//
// #5851 — the lists no live feed reports on (purchase orders, customer
// orders, bank and stock movements) are read again with the others.
import 'dart:async';

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/backend/server_reach.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/realtime/old_reads.dart';
import 'package:deskilo/core/realtime/realtime_providers.dart';
import 'package:deskilo/core/realtime/realtime_sync.dart';
import 'package:deskilo/core/realtime/resume_resync.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_store.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

const _ws = Workspace(
  id: 'ws-a',
  name: 'ws-a',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'GOODCODE22',
);

class _Sync implements RealtimeSync {
  @override
  Stream<String> watch(String workspaceId) => StreamController<String>().stream;
  @override
  Stream<String> watchAccount() => StreamController<String>().stream;
}

/// The demo plan repository, counting how often the plan cache is busted.
class _CountingPlans extends FakeFloorPlanRepository {
  int busts = 0;
  @override
  Future<void> invalidateCache() async => busts++;
}

class _Clock implements Clock {
  DateTime instant = DateTime.utc(2026, 10, 30, 9);
  @override
  DateTime now() => instant;
}

/// What a colleague adds while this device is away: how many records of each kind the server has.
class _Server extends Fake implements PurchaseOrderRepository {
  int records = 1;

  @override
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId) async => [
    for (var i = 0; i < records; i++)
      PurchaseOrder(
        id: 'po-$i',
        reference: 'PO-$i',
        supplierId: 's',
        supplierName: 'Supplier',
        state: PurchaseOrderState.sent,
        currency: 'EUR',
        revision: 1,
        lines: const [],
      ),
  ];
}

class _CustomerOrders extends Fake implements CustomerOrderRepository {
  _CustomerOrders(this.server);
  final _Server server;

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async => orderPageOf([
    for (var i = 0; i < server.records; i++)
      CustomerOrder(id: 'co-$i', subjectId: 'c', reference: 'SO-$i', status: OrderStatus.confirmed, revisions: const []),
  ], query);
}

class _Bank extends Fake implements BankStatementRepository {
  _Bank(this.server);
  final _Server server;

  @override
  Future<List<StoredBankStatement>> fetchStatements(String workspaceId) async => [
    StoredBankStatement(
      id: 'st',
      format: BankFileFormat.camt053,
      account: 'NL00TEST',
      currency: 'EUR',
      from: DateTime.utc(2026, 10),
      to: DateTime.utc(2026, 10, 30),
      lineCount: server.records,
      openCount: server.records,
    ),
  ];
}

class _Stock extends Fake implements StockQueries {
  _Stock(this.server);
  final _Server server;

  @override
  Future<StockPage<StockMovementRow>> movementsPage(
    String workspaceId, {
    String? itemId,
    String? locationId,
    int limit = 50,
    StockCursor? after,
  }) async => StockPage(complete: true, rows: [for (var i = 0; i < server.records; i++) _movement('m-$i')]);
}

final _one = ExactQuantity.parse('1');

StockMovementRow _movement(String id) => StockMovementRow(
  workspaceId: 'ws-a',
  id: id,
  itemId: 'i',
  itemName: 'Wine',
  lotId: null,
  lotCode: null,
  fromLocationId: 'v',
  fromLocationCode: 'SUPPLIER',
  toLocationId: 'l',
  toLocationCode: 'MAIN',
  quantity: _one,
  unit: 'H87',
  enteredQuantity: _one,
  enteredUnit: 'H87',
  occurredAt: DateTime.utc(2026, 10, 30),
  reason: 'receipt',
  unitCost: null,
  causes: const {},
);

/// The sequence a browser tab or a phone runs through when it leaves the
/// screen and comes back after [away].
Future<void> _leaveAndReturn(
  WidgetTester tester,
  _Clock clock,
  Duration away,
) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  clock.instant = clock.instant.add(away);
  for (final s in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pump(kRealtimeDebounce + const Duration(milliseconds: 10));
  await tester.pump();
}

void main() {
  late _Clock clock;
  late _CountingPlans plans;
  late _Server server;
  late ServerReach reach;
  late ProviderContainer container;

  Future<List<RealtimeInvalidator>> start(WidgetTester tester) async {
    clock = _Clock();
    plans = _CountingPlans();
    server = _Server();
    final ages = ReadAges(clock: clock, reads: readsWithoutFeed);
    container = ProviderContainer(
      observers: [ages],
      overrides: [
        readAgesProvider.overrideWithValue(ages),
        serverReachProvider.overrideWithValue(reach = ServerReach()),
        ...realtimeWiringFromApp,
        ...realtimeSyncOverrides(_Sync()),
        floorPlanRepositoryProvider.overrideWithValue(plans),
        purchaseOrderRepositoryProvider.overrideWithValue(server),
        customerOrderRepositoryProvider.overrideWithValue(_CustomerOrders(server)),
        bankStatementRepositoryProvider.overrideWithValue(_Bank(server)),
        stockQueriesProvider.overrideWithValue(_Stock(server)),
        currentWorkspaceProvider.overrideWith((ref) async => _ws),
        clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
    final notifiers = <RealtimeInvalidator>[];
    for (final target in RealtimeTarget.values) {
      final provider = realtimeInvalidatorProvider(target);
      final sub = container.listen(provider, (_, _) {});
      addTearDown(sub.close);
      await container.read(provider.future);
      notifiers.add(container.read(provider.notifier));
    }
    await tester.pump();
    return notifiers;
  }

  testWidgets('5 × inactive → resumed (alt-tab): no resync, no bust', (
    tester,
  ) async {
    final notifiers = await start(tester);
    for (var i = 0; i < 5; i++) {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(kRealtimeDebounce + const Duration(milliseconds: 10));
    }
    await tester.pump();
    expect([for (final n in notifiers) n.appliedBatches], [0, 0]);
    expect(plans.busts, 0);
  });

  testWidgets('away past the threshold: exactly one resync per target', (
    tester,
  ) async {
    final notifiers = await start(tester);
    final threshold = container.read(resumeResyncAfterProvider);
    await _leaveAndReturn(tester, clock, threshold);
    expect([for (final n in notifiers) n.appliedBatches], [1, 1]);
    // The kiosk asleep overnight (#577) wakes up fresh as well.
    await _leaveAndReturn(tester, clock, const Duration(hours: 10));
    expect([for (final n in notifiers) n.appliedBatches], [2, 2]);
  });

  testWidgets('away for less than the threshold: no resync', (tester) async {
    final notifiers = await start(tester);
    final threshold = container.read(resumeResyncAfterProvider);
    await _leaveAndReturn(
      tester,
      clock,
      threshold - const Duration(seconds: 1),
    );
    expect([for (final n in notifiers) n.appliedBatches], [0, 0]);
    expect(plans.busts, 0);
  });

  group('what a colleague added during the break is there after it, on a list no live feed reports on:', () {
    const movements = (workspaceId: 'ws-a', itemId: null, locationId: null);
    final lists = <String, (ProviderListenable<Object?>, int Function(ProviderContainer))>{
      'a purchase order': (
        purchaseOrdersProvider('ws-a'),
        (c) => c.read(purchaseOrdersProvider('ws-a')).requireValue.length,
      ),
      'a customer order': (
        customerOrderPagesProvider((workspaceId: 'ws-a', customer: null)),
        (c) => c.read(customerOrderPagesProvider((workspaceId: 'ws-a', customer: null))).requireValue.rows.length,
      ),
      'a bank movement': (
        bankStatementsProvider('ws-a'),
        (c) => c.read(bankStatementsProvider('ws-a')).requireValue.single.lineCount,
      ),
      'a stock movement': (
        stockMovementsWalkProvider(movements),
        (c) => c.read(stockMovementsWalkProvider(movements)).rows.length,
      ),
    };
    for (final MapEntry(key: name, value: (list, count)) in lists.entries) {
      testWidgets(name, (tester) async {
        await start(tester);
        final page = container.listen<Object?>(list, (_, _) {});
        addTearDown(page.close);
        await tester.pump();
        await tester.pump();
        expect(count(container), 1);

        server.records = 2;
        await _leaveAndReturn(tester, clock, container.read(resumeResyncAfterProvider));
        reach.answered();
        await tester.pump(AppDurations.pageSettled);
        await tester.pump();
        expect(count(container), 2);
      });
    }
  });
}

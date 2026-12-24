// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "View as" changes who looks, never what the visitor did: the goods one person put away and the lines they counted are
// there for the next, over the same session's data, while what each person may see is their own. The session is the real
// one and the container is made as the Demo makes it, one after the other; no page is needed to read these ports.
@Timeout(Duration(seconds: 45))
library;

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_cycle_counts.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _ws = demoFirstSpaceId;

/// Goods of the reference business no lot of which is kept: only they may go below zero.
const _milk = 'demo-item-milk';

/// Puts [quantity] of the first line of the seeded delivery away at the main store, as the person of [container].
Future<PutAwayResult> _putAway(ProviderContainer container, String quantity, String request) async {
  final places = {for (final p in await container.read(stockConfigCommandsProvider).places(_ws)) p.code: p.id};
  return container.read(stockReceivingCommandsProvider).putAway(_ws, 'demo-receipt-4', [
    PutAwayAllocation(lineNo: 1, quantity: quantity, locationId: places['MAIN']!),
  ], request);
}

/// The order the seeded delivery came on.
String _orderOf(ProviderContainer container) {
  final orders = container.read(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository;
  return orders.receipts.firstWhere((r) => r.id == 'demo-receipt-4').orderId;
}

/// What the business holds of [itemId], over all its places and lots.
Future<ExactQuantity> _onHand(ProviderContainer container, String itemId) async {
  final page = await container.read(stockQueriesProvider).onHandPage(_ws, itemId: itemId, limit: 200);
  return page.rows.fold<ExactQuantity>(ExactQuantity.zero, (sum, row) => sum + row.quantity);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('goods the owner put away stand for the administrator: on the order, on its bill and on hand', () async {
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.owner);
    final done = await _putAway(owner, '40', 'req-owner');
    final moved = done.allocations.single;
    final held = await _onHand(owner, moved.itemId);

    final admin = await visit.lookAs(DemoPersona.admin);
    final trace = admin.read(stockTraceReaderProvider);
    final order = await trace.documentGoods(_ws, 'order', _orderOf(admin));
    expect(order.rows.map((r) => r.movementId), [moved.movementId], reason: 'the order still shows its goods');
    final bill = await trace.documentGoods(_ws, 'bill', 'demo-bill-beans');
    expect(bill.rows.map((r) => r.movementId), [moved.movementId], reason: 'and so does its bill');
    expect(await _onHand(admin, moved.itemId), held);
    expect(await admin.read(stockQueriesProvider).movement(_ws, moved.movementId), isNotNull);
  });

  test('a delivery one person put away cannot be put away again by the next', () async {
    final visit = DemoVisit();
    final first = await _putAway(await visit.lookAs(DemoPersona.owner), '40', 'req-owner');

    final admin = await visit.lookAs(DemoPersona.admin);
    final held = await _onHand(admin, first.allocations.single.itemId);
    await expectLater(_putAway(admin, '40', 'req-admin'), throwsA(isA<StockConfigRefused>()));
    expect(await _onHand(admin, first.allocations.single.itemId), held, reason: 'a refusal moves nothing');
    // the same request again answers what was done and does nothing
    expect((await _putAway(admin, '40', 'req-owner')).replayed, isTrue);
  });

  test('what is left of a delivery is put away by the next person, and moved on', () async {
    final visit = DemoVisit();
    await _putAway(await visit.lookAs(DemoPersona.owner), '15', 'req-part');

    final admin = await visit.lookAs(DemoPersona.admin);
    final rest = await _putAway(admin, '25', 'req-rest');
    final receiving = admin.read(stockReceivingCommandsProvider);
    expect(await receiving.allocations(_ws, 'demo-receipt-4'), hasLength(2));
    expect(await receiving.allocationsOfOrder(_ws, _orderOf(admin)), hasLength(2));
    expect(rest.replayed, isFalse);
  });

  test("the goods follow the settings the person looking has open, not those of the person before", () async {
    final visit = DemoVisit();
    final milk = await _onHand(await visit.lookAs(DemoPersona.owner), _milk);
    final more = (milk + ExactQuantity.parse('1')).text;

    final admin = await visit.lookAs(DemoPersona.admin);
    final places = {for (final p in await admin.read(stockConfigCommandsProvider).places(_ws)) p.code: p.id};
    Future<void> takeOut(String request) => admin.read(stockOperationsProvider).takeOut(
      _ws,
      StockTakeOutReason.loss,
      [StockLineDraft(itemId: _milk, quantity: more, fromLocationId: places['MAIN']!)],
      request,
      loss: const StockLoss(cause: StockLossCause.damaged),
    );
    await expectLater(takeOut('req-off'), throwsA(isA<StockNotEnough>()));
    await admin.read(settingsRepositoryProvider).setValue(workspaceId: _ws, key: 'stock.allow_negative', value: true);
    admin.invalidate(currentSettingsCaptureProvider);
    await admin.read(currentSettingsProvider.future);
    await takeOut('req-on');
    expect(await _onHand(admin, _milk) < ExactQuantity.zero, isTrue, reason: 'the setting now allows it');
  });

  test('a line counted by one person is counted for the next, and each sees what is theirs to see', () async {
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.owner);
    final counts = owner.read(stockCycleCountsProvider);
    final task = (await counts.tasks(_ws)).first.taskId;
    final lines = (await counts.task(_ws, task)).lines.map((l) => l.lineId).toList();
    expect(lines.length, greaterThan(1), reason: 'one line for each of two counters');
    final seen = await counts.countLine(_ws, lines[0], '3', 'req-count-owner');
    expect(seen.baseline, isNotNull, reason: 'the owner sees what the ledger expects');

    final blind = (await visit.lookAs(DemoPersona.member)).read(stockCycleCountsProvider);
    CountLineState stateOf(CountTask t, String id) => t.lines.firstWhere((l) => l.lineId == id).state;
    expect(stateOf(await blind.task(_ws, task), lines[0]), CountLineState.counted);
    final told = await blind.countLine(_ws, lines[1], '3', 'req-count-member');
    expect(told.baseline, isNull, reason: 'a blind counter is told the line is counted, not what was expected');
    expect(told.difference, isNull);

    final again = (await visit.lookAs(DemoPersona.owner)).read(stockCycleCountsProvider);
    final now = await again.task(_ws, task);
    expect([stateOf(now, lines[0]), stateOf(now, lines[1])], everyElement(CountLineState.counted));
  });

  test('a unit one person made is there for the next, and converts for them', () async {
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.owner);
    await owner.read(workspaceUnitsProvider).save(
      _ws,
      requestId: 'req-unit',
      draft: const MeasureUnitDraft(code: 'crate', label: 'Crate', dimension: UnitDimension.count, factorNum: 24, factorDen: 1),
    );

    final admin = await visit.lookAs(DemoPersona.admin);
    expect((await admin.read(workspaceUnitsProvider).units(_ws)).map((u) => u.code), contains('crate'));
    final conversions = await admin.read(unitConversionsProvider).conversions(_ws);
    expect(conversions.map((c) => c.fromUnit), contains('crate'));
  });

  test('a Demo started over has goods of its own', () async {
    final visit = DemoVisit();
    await _putAway(await visit.lookAs(DemoPersona.owner), '40', 'req-owner');

    final fresh = await visit.startOver();
    expect(await fresh.read(stockReceivingCommandsProvider).allocations(_ws, 'demo-receipt-4'), isEmpty);
    expect((await _putAway(fresh, '40', 'req-owner')).replayed, isFalse);
  });
}

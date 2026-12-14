// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4904 -- in the Demo, a product a member consumes on their bill leaves the stock once the charge is confirmed, as the
// server's confirmation takes it (1184): the confirmation names the goods, the ledger books them out of the main store,
// a refused charge names none, an item the ledger does not keep and a shelf that holds less move nothing.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _mugs = 'demo-item-mugs';

Future<ExactQuantity> _main(DemoStockLedger ledger) async {
  final places = await ledger.placeConfigs();
  var total = ExactQuantity.zero;
  for (final row in await ledger.onHand(itemId: _mugs)) {
    final place = places[row.locationId];
    if (place != null && !place.virtual && !place.inTransit) total = total + row.quantity;
  }
  return total;
}

void main() {
  test('a confirmed consumption names its goods; a refused one names none', () async {
    final f = DemoFixture.build(now: DateTime.utc(2026, 5, 13, 10));
    WorkspaceEvent charge(String id) => WorkspaceEvent(
          id: id,
          workspaceId: f.money.invoices.first.workspaceId,
          type: EventType.serviceCharge,
          action: EventAction.submitted,
          // member-2's own consumption, as the seed's: the owner decides it
          actorMemberId: 'member-2',
          subjectMemberId: 'member-2',
          payload: const {'service_id': _mugs, 'name': 'Mugs', 'price_cents': 800, 'quantity': 2, 'amount_cents': 1600},
          status: EventStatus.pending,
          createdAt: DateTime.utc(2026, 5, 13, 9),
        );
    f.events.events
      ..add(charge('evt-4904-yes'))
      ..add(charge('evt-4904-no'));
    final seen = <String>[];
    f.money.onConsumedGoods = (g) => seen.add(g.eventId);
    await f.events.respond('evt-4904-yes', accept: true);
    await f.events.respond('evt-4904-no', accept: false);
    expect(f.money.consumedGoods.where((g) => g.eventId.startsWith('evt-4904')),
        [(eventId: 'evt-4904-yes', itemId: _mugs, quantity: 2)]);
    expect(seen, ['evt-4904-yes'], reason: 'the stock kit, once open, is told of each new one');
  });

  test('the ledger books a consumption out of the main store; an unknown item or a short shelf moves nothing', () async {
    const ws = 'ws-1';
    final ledger = DemoStockLedger(ws, DemoStockConfigCommands(ws));
    final before = await _main(ledger);
    await ledger.sellOnCharge('evt-1', _mugs, 2);
    expect(await _main(ledger), before - ExactQuantity.parse('2'));
    await ledger.sellOnCharge('evt-2', 'not-an-item', 2);
    await ledger.sellOnCharge('evt-3', _mugs, 100000);
    expect(await _main(ledger), before - ExactQuantity.parse('2'), reason: 'neither moved anything');
  });
}

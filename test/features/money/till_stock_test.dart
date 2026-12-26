// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4520 -- an item shows its stock at the till: its key says how many are in stock, in the reader's own format and the
// item's unit; a key of an item that does not show it says nothing more; the Demo reads the stock as the server does.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_item_compositions.dart';
import 'package:deskilo/core/demo/data/demo_item_groups.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_till_lots.dart' show DemoTillStock;
import 'package:deskilo/features/money/data/supabase_counter_till.dart' show tillStockOf;
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// A till that answers the stock of one item.
class _Port implements TillStockPort {
  int reads = 0;
  @override
  Future<Map<String, String>> stockOnKeys(String workspaceId, {String? tillId}) async {
    reads++;
    return {'mugs': '12'};
  }
}

void main() {
  test('the till reads the stock only where the business asked for it (counterStockOnKeys)', () async {
    for (final (on, want) in [(false, <String, String>{}), (true, {'mugs': '12'})]) {
      final port = _Port();
      final c = ProviderContainer(overrides: [
        tillStockPortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.counterTillSessions, if (on) WorkspaceFeature.counterStockOnKeys}),
      ]);
      addTearDown(c.dispose);
      expect(await c.read(tillStockProvider('ws-1').future), want);
      expect(port.reads, on ? 1 : 0, reason: on ? 'asked for: the till reads it' : 'not asked for: nothing is read');
    }
  });

  testWidgets(
    'a key of an item that shows its stock says how many are in stock; another key says nothing more',
    (tester) async {
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Column(
            children: [
              tillKeyLabel(
                context,
                const TillKey(
                  id: 'mugs',
                  name: 'Mugs',
                  unit: 'piece',
                  inStock: '12',
                ),
              ),
              tillKeyLabel(
                context,
                const TillKey(id: 'milk', name: 'Oat milk', unit: 'l'),
              ),
              tillKeyLabel(
                context,
                const TillKey(
                  id: 'jam',
                  name: 'Jam',
                  unit: 'piece',
                  inStock: '0',
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('till-key-stock-mugs')), findsOneWidget);
      expect(
        find.textContaining(_en.tillKeyInStock('').trim()),
        findsNWidgets(2),
      );
      expect(find.byKey(const ValueKey('till-key-stock-milk')), findsNothing);
      expect(
        find.byKey(const ValueKey('till-key-stock-jam')),
        findsOneWidget,
        reason: '0 in stock is said, and the item still sells',
      );
    },
  );

  test('the Demo reads the stock of the items that show it, over their places, and no other', () async {
    const ws = 'ws-1';
    final config = DemoStockConfigCommands(ws);
    final ledger = DemoStockLedger(ws, config);
    final made = DemoItemCompositions(ledger, config, () => const [], permissions: () => const {}, isOn: () => true);
    final stock = await DemoTillStock(
      ledger,
      DemoItemGroups(ws, config, () => DateTime(2026, 11, 28)),
      enoughFor: made.enoughFor,
    ).stockOnKeys(ws);
    // #4812 -- what can be sold: the shelves, not the road between sites nor a place of the server's
    final places = await ledger.placeConfigs();
    var mugs = ExactQuantity.zero;
    var onTheRoad = ExactQuantity.zero;
    for (final row in await ledger.onHand(itemId: 'demo-item-mugs')) {
      final place = places[row.locationId]!;
      if (place.inTransit) onTheRoad = onTheRoad + row.quantity;
      if (place.virtual || place.inTransit) continue;
      mugs = mugs + row.quantity;
    }
    // the set has no stock of its own: its key says how many can be packed, two mugs each
    expect(stock, {'demo-item-mugs': mugs.text, 'demo-item-coffee-set': '${(mugs.micro ~/ ExactQuantity.parse('2').micro)}'});
    expect(onTheRoad.isZero, isFalse, reason: 'the Demo has mugs on the road, which the key does not count');
  });

  // #4812 -- the Demo's seed books its deliveries a moment after the space opens: the keys wait for them, so the first
  // figure is the one the key keeps (the Mugs key read 52, then 34 without a sale)
  test('the Demo\'s keys wait for the seed\'s deliveries before they count', () async {
    const ws = 'ws-1';
    final config = DemoStockConfigCommands(ws);
    final ledger = DemoStockLedger(ws, config);
    final seed = Completer<void>();
    final groups = DemoItemGroups(ws, config, () => DateTime(2026, 11, 28));
    final before = (await DemoTillStock(ledger, groups).stockOnKeys(ws))['demo-item-mugs']!;
    final read = DemoTillStock(ledger, groups, ready: seed.future).stockOnKeys(ws);
    await ledger.sellOnDelivery('seed-delivery', [(itemId: 'demo-item-mugs', quantity: ExactQuantity.parse('12'))]);
    seed.complete();
    expect((await read)['demo-item-mugs'], (ExactQuantity.parse(before) - ExactQuantity.parse('12')).text,
        reason: 'read after the seed, not before it');
  });

  test('the server\'s answer is read by item, every digit kept', () {
    expect(
      tillStockOf([
        {'item_id': 'a', 'quantity': '12.500000'},
        {'item_id': 'b', 'quantity': 0},
        {'quantity': 3},
      ]),
      {'a': '12.500000', 'b': '0'},
    );
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an item is made of: the checks of the form, and the Demo's twin of the server's rules.
import 'package:deskilo/core/demo/data/demo_item_compositions.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

/// A component as the form holds it.
CompositionPartDraft _part(String item, String quantity, String unit, {String waste = '0'}) => CompositionPartDraft(
  itemId: item,
  quantity: ExactQuantity.parse(quantity),
  unit: unit,
  wastePercent: ExactQuantity.parse(waste),
);

void main() {
  late Set<WorkspacePermission> held;
  late DemoItemCompositions port;

  setUp(() {
    held = {WorkspacePermission.manageStock};
    final config = DemoStockConfigCommands(_ws);
    final conversions = DemoUnitConversions();
    port = DemoItemCompositions(
      DemoStockLedger(_ws, config, null, null, conversions),
      config,
      () => conversions.rows(_ws),
      permissions: () => held,
      isOn: () => true,
    );
  });

  Future<int> save(List<CompositionPartDraft> parts, {String item = DemoStockLedger.coffeeSetId, int read = 1, String request = 'r1'}) =>
      port.save(_ws, itemId: item, variantId: null, expectedRevision: read, requestId: request, parts: parts);
  Matcher refused(String field, StockRefusal reason) => throwsA(
    isA<StockConfigRefused>().having((e) => e.field, 'field', field).having((e) => e.reason, 'reason', reason),
  );

  test('the form refuses what needs no server', () {
    final problems = checkComposition('dish', [
      _part('dish', '1', 'kg'),
      _part('flour', '0', 'kg', waste: '100'),
      _part('salt', '1', 'kg'),
      _part('salt', '2', 'kg'),
    ]);
    expect(problems, {
      'parts[0].item_id': StockRefusal.compositionInsideItself,
      'parts[1].quantity': StockRefusal.compositionQuantity,
      'parts[1].waste_percent': StockRefusal.compositionWaste,
      'parts[3].item_id': StockRefusal.compositionTwice,
    });
  });

  test('how many can be made is told only to who may see the stock', () async {
    expect((await port.compositions(_ws, DemoStockLedger.coffeeSetId)).single.enoughFor, greaterThan(0));
    held = {WorkspacePermission.manageServices};
    expect((await port.compositions(_ws, DemoStockLedger.coffeeSetId)).single.enoughSaid, isFalse);
  });

  test('one request writes one revision, and an older revision is refused', () async {
    expect(await save([_part('demo-item-mugs', '1', 'piece')]), 2);
    expect(await save([_part('demo-item-mugs', '1', 'piece')]), 2);
    await expectLater(save([_part('demo-item-mugs', '3', 'piece')], request: 'r2'), throwsA(isA<StockConfigStale>()));
    expect(await save(const [], read: 2, request: 'r3'), 3);
    expect((await port.compositions(_ws, DemoStockLedger.coffeeSetId)).single.parts, isEmpty);
  });

  test('the refusals name the line, and the stock that stands in the way', () async {
    await expectLater(save([_part(DemoStockLedger.coffeeSetId, '1', 'piece')]), refused('parts[0].item_id', StockRefusal.compositionInsideItself));
    await expectLater(save([_part('demo-item-mugs', '1', 'kg')]), refused('parts[0].unit', StockRefusal.compositionUnitFactor));
    await expectLater(save([_part('demo-item-beans', '1', 'kg')], item: 'demo-item-mugs', read: 0), refused('item_id', StockRefusal.compositionHasStock));
  });
}

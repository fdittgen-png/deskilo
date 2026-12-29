// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The preview of a changed group names the items: from which value to which, what keeps its own, what cannot change and why, a
// long list folded and what the server left out counted; and the form of a stored item says what another group changes.
import 'package:deskilo/core/demo/data/demo_item_groups.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/presentation/item_group_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'stock_item_uses_app.dart';

/// A line of a preview.
GroupPreviewRow _row(String item, String parameter, ItemGroupEffect effect, {Object? from, Object? to, String? reason, bool hidden = false}) =>
    GroupPreviewRow(itemId: 'id-$item', item: item, parameter: parameter, effect: effect, oldValue: from, newValue: to, reason: reason, hidden: hidden);

/// Shows [rows] as the sheet of a group does, on a phone.
Future<void> _show(WidgetTester tester, Map<String, GroupImpact> impact, List<GroupPreviewRow> rows) async {
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final preview = GroupSaved(groupId: 'g', revision: 2, created: false, applied: false, items: 9, impact: impact, skipped: const [], rows: rows);
  await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: ItemGroupPreviewCard(preview: preview))), size: const Size(390, 844));
  await tester.pump();
}

void main() {
  testWidgets('each item is named with its values, an id by its name and a price as money', (tester) async {
    await _show(tester, const {
      'default_sale_price_cents': GroupImpact(affected: 1, keptOwn: 1, skipped: 0),
      'vat_rate_id': GroupImpact(affected: 2, keptOwn: 0, skipped: 0),
      'tracking': GroupImpact(affected: 0, keptOwn: 0, skipped: 1),
    }, [
      _row('Cream', 'tracking', ItemGroupEffect.cannot, from: 'none', to: 'lot', reason: 'has_movements'),
      _row('Milk', 'default_sale_price_cents', ItemGroupEffect.changes, from: 200, to: 250),
      _row('Milk', 'vat_rate_id', ItemGroupEffect.changes, to: {'name': 'Reduced', 'percent': 5.5}),
      _row('Yogurt', 'vat_rate_id', ItemGroupEffect.changes, hidden: true),
      _row('Yogurt', 'default_sale_price_cents', ItemGroupEffect.keepsOwn, from: 300, to: 250),
    ]);
    expect(tester.takeException(), isNull, reason: 'nothing runs over at 390 px with text at 200 %');
    expect(find.text('Cream cannot change: ${usesEn.itemGroupReasonHasMovements}'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Milk: .*2\.00.* → .*2\.50')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Yogurt keeps its own: .*3\.00')), findsOneWidget);
    expect(find.textContaining(RegExp('^Milk: ${usesEn.itemGroupNotSet} → Reduced .*5.5')), findsOneWidget);
    expect(find.text(usesEn.itemGroupRowChangesHidden('Yogurt')), findsOneWidget);
  });

  testWidgets('more than five items fold in, and what the server did not name is said', (tester) async {
    await _show(tester, const {'min_age': GroupImpact(affected: 154, keptOwn: 0, skipped: 0)}, [
      for (var i = 0; i < 34; i++) _row('Wine $i', 'min_age', ItemGroupEffect.changes, from: 16, to: 18),
    ]);
    expect(find.textContaining('16 → 18'), findsNWidgets(5));
    expect(find.text('and 120 more'), findsOneWidget);
    await tester.ensureVisible(find.text('Show all 34'));
    await tester.tap(find.text('Show all 34'));
    await tester.pump();
    expect(find.textContaining('16 → 18'), findsNWidgets(34));
    expect(find.text('and 120 more'), findsOneWidget);
  });

  test('an older server names what it could not reach by id only: no id is taken for a name', () {
    final saved = GroupSaved.fromJson(const {'group_id': 'g', 'parameters': <String, Object?>{}, 'skipped': [{'item_id': 'i-1', 'parameter': 'tracking', 'reason': 'has_movements'}]});
    expect((saved.rows.single.item, saved.rows.single.effect), (null, ItemGroupEffect.cannot));
  });

  test('the Demo names its items as the server does: from its own data, and for a group under another parent too', () async {
    final groups = DemoItemGroups('ws-1', DemoStockConfigCommands('ws-1'), () => DateTime(2026, 12, 29), namesOf: () async => {'demo-item-milk': 'Milk', 'demo-item-syrup': 'Syrup', 'demo-item-beans': 'Beans'});
    Future<List<String>> preview(String id, {String? parent, Map<String, Object?> parameters = const {}}) async {
      final group = (await groups.groups('ws-1')).firstWhere((g) => g.id == id);
      final saved = await groups.save('ws-1', requestId: 'r', groupId: id, expectedRevision: group.revision, body: ItemGroupDraft(name: group.name, parentId: parent, parameters: parameters), apply: false);
      return [for (final r in saved.rows) '${r.item} ${r.parameter} ${r.effect.wire} ${r.oldValue}>${r.newValue}'];
    }

    expect(await preview('demo-group-drinks', parameters: {'shelf_life_days': 120}), ['Milk shelf_life_days changes 180>120', 'Syrup shelf_life_days keeps_own 365>120']);
    expect(
      await preview('demo-group-hot', parent: 'demo-group-home'),
      containsAll(['Beans count_every_days changes 14>null', 'Beans vat_rate_id changes {name: Standard, percent: 20.0}>null']),
    );
    expect(await preview('demo-group-hot', parent: 'demo-group-drinks'), isEmpty, reason: 'the preview left the group where it is');
  });

  testWidgets('the form of a stored item says what another group changes, and lists it', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks()
      ..moveOf = (_) => GroupAssigned(applied: false, affected: 1, skipped: const [], unchanged: false, rows: [
        _row('Cola', 'min_age', ItemGroupEffect.changes, to: 16),
        _row('Cola', 'shelf_life_days', ItemGroupEffect.keepsOwn, from: 3, to: 180),
      ]);
    await usesOpen(tester, shop, stored: usesStored());
    expect(usesKey('stock-item-form-group-move'), findsNothing, reason: 'the item stays where it is');
    await usesChoose(tester, 'stock-item-form-group', usesEn.itemGroupAssignNone);
    expect(find.text(usesEn.stockItemGroupMoveChanges(1)), findsOneWidget);
    await usesTap(tester, 'stock-item-form-group-move-show');
    expect(find.text('${usesEn.itemGroupMinAge}: ${usesEn.itemGroupNotSet} → 16'), findsOneWidget);
    expect(find.text(usesEn.itemGroupRowKeeps(usesEn.stockEditShelfLife, '3')), findsOneWidget);
    expect(shop.group, 'g-drinks', reason: 'looking moves nothing');
  });

  testWidgets('a move that cannot be read is said with a way to try again, never as a zero', (tester) async {
    var fails = true;
    final shop = UsesShop()
      ..drinks = usesDrinks()
      ..moveOf = (_) => fails ? throw StateError('no answer') : const GroupAssigned(applied: false, affected: 0, skipped: [], unchanged: false);
    await usesOpen(tester, shop, stored: usesStored());
    await usesChoose(tester, 'stock-item-form-group', usesEn.itemGroupAssignNone);
    expect(usesKey('stock-item-form-group-move-failed'), findsOneWidget);
    expect(usesKey('stock-item-form-group-move'), findsNothing);
    fails = false;
    await usesTap(tester, 'inline-banner-action');
    expect(find.text(usesEn.stockItemGroupMoveChanges(0)), findsOneWidget);
  });
}

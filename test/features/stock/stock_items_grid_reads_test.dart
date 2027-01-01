// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The grid of the stock measures its columns from the items loaded, once: an
// arrow key, which comes ten times a second while it is held, and the keyboard
// coming and going read no cell of any item again. The columns are measured
// from every item loaded, so a search, which shows fewer, moves none of them.
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/presentation/stock_items_grid.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/mouse.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'stock_items_fakes.dart';

/// How often the name or the quantity of any item was read.
var _read = 0;

class _Item extends StockRegistryRow {
  _Item(int i, {String? onHand})
    : super(
        itemId: 'i-$i',
        itemName: 'Item $i',
        unit: 'piece',
        priceCents: 100 + i,
        onHand: ExactQuantity.parse(onHand ?? '$i'),
      );

  @override
  String get label {
    _read++;
    return super.label;
  }

  @override
  ExactQuantity get onHand {
    _read++;
    return super.onHand;
  }
}

Future<void> _pump(WidgetTester tester, List<StockRegistryRow> loaded, {List<StockRegistryRow>? shown}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: StockItemsGrid(
        workspaceId: 'ws-1',
        loaded: loaded,
        rows: shown ?? loaded,
        separator: '-',
        selected: null,
        sort: const RecordsQuery(sortColumn: 'name'),
        onSort: (_) {},
        onTick: (_, {required on}) {},
        actionsOf: (_) => const [],
        onOpen: (_) {},
      ),
    ),
    size: const Size(1280, 800),
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement}),
    ],
  );
  await tester.pumpAndSettle();
}

String? _stoodOn(WidgetTester tester) => tester
    .widgetList<RecordRow<StockRegistryRow>>(find.byType(RecordRow<StockRegistryRow>))
    .where((r) => r.focused)
    .firstOrNull
    ?.row
    .itemId;

void main() {
  setUpAll(loadRealFonts);

  testWidgets('ten arrow keys over 3,000 items read no cell again, nor does the keyboard coming and going', (tester) async {
    await connectMouse(tester);
    await _pump(tester, [for (var i = 1000; i < 4000; i++) _Item(i)]);
    expect(_read, greaterThan(3000), reason: 'every item is measured once');
    final keys = tester.widget<Focus>(find.byKey(const ValueKey('stock-items-grid'))).focusNode!;
    _read = 0;
    keys.requestFocus();
    await tester.pumpAndSettle();
    expect(_stoodOn(tester), 'i-1000');
    for (var i = 1; i <= 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_stoodOn(tester), 'i-${1000 + i}');
    }
    keys.unfocus();
    await tester.pumpAndSettle();
    expect(_stoodOn(tester), isNull, reason: 'a row stands focused only while the grid holds the keys');
    expect(_read, 0);
  });

  testWidgets('a search moves no column: they are measured from the items loaded', (tester) async {
    final loaded = [for (var i = 0; i < 30; i++) _Item(i), _Item(30, onHand: '123456789012')];
    await _pump(tester, loaded);
    Rect head() => tester.getRect(find.byKey(const ValueKey('records-sort-onHand')));
    final before = head();
    await _pump(tester, loaded, shown: loaded.take(3).toList());
    expect(head(), before);
  });
}

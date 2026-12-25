// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 4 -- the stock pages on the kit, measured at 390 and 1440 with the Demo's stock: each list a Records
// page (its table taking the work area at the desk, cards on a phone, the main action worded in the bar and never a
// floating button), the value a dashboard, a count task and where an item is as pages of their own. With SHEET=1
// each case writes its sheet to build/sheets/stock/.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/stock/domain/handling_units.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_cycle_counts.dart';
import 'package:deskilo/features/stock/domain/stock_expiry.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/demo_journey.dart';
import 'desk_walk_kit.dart';
import 'experience_guards.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// A row of the value page's table (the page keeps its name to itself).
typedef _ValueRow = ({String key, String itemId, ExactQuantity quantity, int? valueMinor, bool noLot});

/// One stock page of the slice: its address, its kind and its sheet's name.
typedef _Page = ({String path, PageKind kind, String sheet});

const List<_Page> _pages = [
  (path: '/stock/transfers', kind: PageKind.records, sheet: 'transfers'),
  (path: '/stock/counts', kind: PageKind.records, sheet: 'counts'),
  (path: '/stock/cycle-counts', kind: PageKind.records, sheet: 'cycle-counts'),
  (path: '/stock/groups', kind: PageKind.records, sheet: 'groups'),
  (path: '/stock/units', kind: PageKind.records, sheet: 'units'),
  (path: '/stock/expiry', kind: PageKind.records, sheet: 'expiry'),
  (path: '/stock/value', kind: PageKind.dashboard, sheet: 'value'),
  (path: '/stock/reorder', kind: PageKind.document, sheet: 'reorder'),
  (path: '/stock/opening', kind: PageKind.task, sheet: 'opening'),
  (path: '/stock/cycle-counts/demo-count-task-1', kind: PageKind.task, sheet: 'count-task'),
  (path: '/stock/where/demo-item-shirt', kind: PageKind.document, sheet: 'where'),
];

/// The tables of the slice: their rows and headers, for the guards' row heights and table share.
const List<Type> _tableTypes = [
  RecordsHeader<StockTransfer>,
  RecordsHeader<StockCountRow>,
  RecordsHeader<CountTaskSummary>,
  RecordsHeader<CountPlan>,
  RecordsHeader<CountHistoryRow>,
  RecordsHeader<ItemGroup>,
  RecordsHeader<HandlingUnit>,
  RecordsHeader<(int, ExpiryRow)>,
  RecordsHeader<_ValueRow>,
];

const List<Type> _rowTypes = [
  ..._tableTypes,
  RecordRow<StockTransfer>,
  RecordRow<StockCountRow>,
  RecordRow<CountTaskSummary>,
  RecordRow<CountPlan>,
  RecordRow<CountHistoryRow>,
  RecordRow<ItemGroup>,
  RecordRow<HandlingUnit>,
  RecordRow<(int, ExpiryRow)>,
  RecordRow<_ValueRow>,
];

/// [path] of the Demo's reference business (opened from its stock), its owner signed in, at [size]: the routed app with the Demo's stock.
Future<String> _open(WidgetTester tester, String path, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  // a Demo link opens the stock; the page of the case is one step from there
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  // the counts page is measured with a count on it: one recorded, waiting for its decision
  if (path == '/stock/counts') {
    await tester.runAsync(
      () => container.read(stockReversalsProvider).recordCount('ws-1', (
        countId: 'guard-count',
        itemId: 'demo-item-beans',
        locationId: DemoStockPlace.main,
        observed: '3',
        requestId: 'guard-count',
        variantId: null,
        lotId: null,
        reason: '',
        reasonCode: null,
      )),
    );
  }
  container.read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return container.read(routerProvider).routeInformationProvider.value.uri.path;
}

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final p in _pages) {
    testWidgets('${p.path} at 1440: the desk guards hold, no floating button', (tester) async {
      final semantics = tester.ensureSemantics();
      expect(await _open(tester, p.path, _desk), p.path, reason: 'the page, not where the router sent the owner');
      final details = <String>[];
      expect(
        deskGuardProblems(tester, kind: p.kind, size: _desk, rowTypes: _rowTypes, tableTypes: _tableTypes, details: details),
        isEmpty,
        reason: details.join('\n'),
      );
      if (p.kind == PageKind.records) {
        expect(_tableTypes.any((t) => find.byType(t).evaluate().isNotEmpty), isTrue, reason: 'a table, not cards');
      }
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'stock', name: '${p.sheet}-1440');
      semantics.dispose();
    });

    testWidgets('${p.path} at 390: the phone guards hold, cards and no floating button', (tester) async {
      final semantics = tester.ensureSemantics();
      expect(await _open(tester, p.path, _phone), p.path);
      final details = <String>[];
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      expect(find.byKey(const ValueKey('records-rows')), findsNothing, reason: 'cards on a phone');
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'stock', name: '${p.sheet}-390');
      semantics.dispose();
    });
  }
}

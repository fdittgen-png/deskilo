// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The stock pages while the app is being filmed: what to order, where goods came from and the supplier articles of an
// item name an invented supplier, the one of the supplier's own page; an order or an article goes to the true one.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_trace.dart';
import 'package:deskilo/features/stock/domain/stock_trace_chain.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_chain_section.dart';
import 'package:deskilo/features/stock/presentation/stock_item_actions.dart';
import 'package:deskilo/features/stock/presentation/stock_item_parts.dart';
import 'package:deskilo/features/stock/presentation/stock_reorder_order_list.dart';
import 'package:deskilo/features/stock/presentation/stock_trace_section.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

/// The true name of the supplier.
const _supplier = 'Grossiste Vrai';

/// The id under which the demo's supplier article names its supplier.
const _articleSupplier = 'demo-supplier-lumi';

/// Holds the reads of a page back while there is one; completed with an error, they fail with it.
class _Gate {
  Completer<void>? now;
}

/// The reads of the stock pages, all of goods of one supplier; what is ordered is kept.
class _Stock implements StockReorder, StockTraceReader, StockTraceChainReader {
  _Stock(this.supplier, this.gate);

  final String supplier;
  final _Gate gate;

  /// The supplier each draft order was made for.
  final orderedFrom = <String>[];

  @override
  Future<ReplenishmentList> replenishment(String workspaceId, {String? siteId}) async {
    await gate.now?.future;
    return ReplenishmentList(
      groups: [ReplenishmentGroup(supplierId: supplier, supplierName: _supplier, lines: const [])],
      noSupplier: const [],
    );
  }

  @override
  Future<ReplenishmentDraft> createDraft(
    String workspaceId, {
    required String supplierId,
    required List<ReplenishmentLine> lines,
    required String requestId,
  }) async {
    orderedFrom.add(supplierId);
    return (orderId: 'o', number: 'D-1', withoutPrice: 0);
  }

  @override
  Future<StockTraceAnswer> trace(String workspaceId, String movementId) async {
    await gate.now?.future;
    return StockTraceAnswer(
      traces: [
        StockTrace(
          movementId: movementId,
          quantity: ExactQuantity.parse('1'),
          reason: 'receipt',
          cost: null,
          purchase: const TracePurchase(
            state: TraceState.linked,
            orderId: 'o',
            orderReference: 'PO-1',
            supplierName: _supplier,
            billsState: TraceState.notLinked,
            bills: [],
            billsTruncated: false,
          ),
        ),
      ],
      truncated: false,
    );
  }

  @override
  Future<TraceChain> chain(
    String workspaceId, {
    String? lotId,
    String? pieceId,
    String? movementId,
    String? counterLineId,
  }) async {
    await gate.now?.future;
    return TraceChain(
      subject: 'movement',
      steps: [
        for (final (id, document) in [
          ('m', const TraceDocument(kind: TraceDocumentKind.delivery, label: 'PO-1', supplier: _supplier)),
          ('n', null),
        ])
          TraceStep(
            movementId: id,
            at: DateTime(2026, 12),
            reason: 'receipt',
            quantity: ExactQuantity.parse('1'),
            fromCode: 'A',
            toCode: 'B',
            document: document,
          ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The settings of the items, whose articles are bought from the one supplier.
class _Config extends DemoStockConfigCommands {
  _Config(this.gate) : super('ws');

  final _Gate gate;

  @override
  Future<List<StockSupplierRef>> suppliers(String workspaceId) async {
    await gate.now?.future;
    return const [StockSupplierRef(id: _articleSupplier, name: _supplier)];
  }
}

/// The item whose articles are shown.
final _row = StockRegistryRow(
  itemId: 'demo-item-mugs',
  itemName: 'Mugs',
  unit: 'piece',
  onHand: ExactQuantity.parse('7'),
);

/// The pages of the stock that name a supplier.
final _pages = <String, Widget>{
  'what to order': const StockReorderOrderList(workspaceId: 'ws'),
  'where goods came from': const StockTraceSection(workspaceId: 'ws', movementId: 'm'),
  'the chain of a movement': const StockChainSection(workspaceId: 'ws', movementId: 'm'),
  'the articles of an item': StockItemSuppliersSection(workspaceId: 'ws', row: _row, services: const []),
};

/// What a test looks into behind the page it opened.
typedef _Opened = ({_Stock stock, _Config config, _Gate gate, RecordingOverride filming, String supplier});

/// Opens [page] over a business whose supplier is a member as well.
Future<_Opened> _open(WidgetTester tester, Widget page, {required bool filmed}) async {
  final suppliers = FakeSupplierRepository();
  final supplier = await suppliers.save('ws', const SupplierDraft(name: _supplier));
  suppliers.partyMembers[supplier] = 'member-7';
  suppliers.partyMembers[_articleSupplier] = 'member-7';
  final gate = _Gate();
  final stock = _Stock(supplier, gate);
  final config = _Config(gate);
  final filming = recordingSwitch(start: filmed);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: page)),
    size: const Size(1200, 2000),
    overrides: [
      filming.override,
      supplierRepositoryProvider.overrideWithValue(suppliers),
      stockReorderProvider.overrideWithValue(stock),
      stockTraceReaderProvider.overrideWithValue(stock),
      stockTraceChainReaderProvider.overrideWithValue(stock),
      stockConfigCommandsProvider.overrideWithValue(config),
      enabledFeaturesSyncProvider.overrideWithValue(const {}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases, WorkspacePermission.manageStock}),
    ],
  );
  await _settle(tester);
  return (stock: stock, config: config, gate: gate, filming: filming, supplier: supplier);
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Taps what has [key] and lets the page answer.
Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await _settle(tester);
}

/// Switches filming [on] or off below the page and lets it answer.
Future<void> _turn(WidgetTester tester, _Opened o, {required bool on}) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);
  container.read(o.filming.filming.notifier).turn(on: on);
  await _settle(tester);
}

void main() {
  /// The name the supplier's own page shows.
  final shown = recordingName('member-7', _supplier);

  testWidgets('what to order names the invented supplier, and the draft goes to the true one', (tester) async {
    final o = await _open(tester, _pages['what to order']!, filmed: true);
    expect(find.textContaining(_supplier), findsNothing);
    expect(find.textContaining(shown), findsOneWidget);
    await _tap(tester, ValueKey('stock-order-draft-${o.supplier}'));
    expect(o.stock.orderedFrom, [o.supplier]);
  });

  testWidgets('the editor of the articles names the invented supplier, and an article is saved for the true one', (
    tester,
  ) async {
    final o = await _open(tester, _pages['the articles of an item']!, filmed: true);
    await _tap(tester, stockItemActionKey(StockItemActionKind.suppliers, _row));
    expect(find.textContaining(_supplier), findsNothing);
    expect(find.textContaining(shown), findsNWidgets(2), reason: 'the section and the list of the editor');

    await _tap(tester, const ValueKey('stock-mapping-demo-map-1'));
    expect(find.textContaining(_supplier), findsNothing);
    await _tap(tester, const ValueKey('stock-mapping-save'));
    final saved = (await o.config.mappings('ws')).singleWhere((m) => m.id == 'demo-map-1');
    expect(saved.revision, 2);
    expect(saved.supplierId, _articleSupplier);
  });

  testWidgets('an article open when filming starts is saved for the true supplier with what was typed', (tester) async {
    final o = await _open(tester, _pages['the articles of an item']!, filmed: false);
    await _tap(tester, stockItemActionKey(StockItemActionKind.suppliers, _row));
    await _tap(tester, const ValueKey('stock-mapping-demo-map-1'));
    await tester.enterText(find.byKey(const ValueKey('stock-mapping-article')), 'A-9');

    await _turn(tester, o, on: true);
    await _tap(tester, const ValueKey('stock-mapping-save'));
    final saved = (await o.config.mappings('ws')).singleWhere((m) => m.id == 'demo-map-1');
    expect((saved.revision, saved.supplierId, saved.articleRef), (2, _articleSupplier, 'A-9'));
  });

  for (final MapEntry(key: name, value: page) in _pages.entries) {
    testWidgets('$name drops the supplier of before when filming starts or ends', (tester) async {
      final o = await _open(tester, page, filmed: false);
      expect(find.textContaining(_supplier), findsOneWidget);

      final gate = o.gate.now = Completer<void>();
      await _turn(tester, o, on: true);
      expect(find.textContaining(_supplier), findsNothing, reason: 'while it reads');
      gate.completeError(StateError('no answer'));
      await _settle(tester);
      expect(find.textContaining(_supplier), findsNothing, reason: 'after the failure');
      expect(find.byType(ReadFailureBanner), findsOneWidget);

      o.gate.now = null;
      await tester.tap(find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)));
      await _settle(tester);
      expect(find.textContaining(shown), findsOneWidget);

      final last = o.gate.now = Completer<void>();
      await _turn(tester, o, on: false);
      expect(find.textContaining(shown), findsNothing, reason: 'filming ended, while it reads');
      last.complete();
      await _settle(tester);
      expect(find.textContaining(_supplier), findsOneWidget);
    });
  }
}

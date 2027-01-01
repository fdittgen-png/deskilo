// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4172 (B) -- the returns and corrections as a person uses them, on the
// Demo's one ledger: the movement of a delivery shows how much of it can still
// be reversed, a part goes back to its supplier from the place the goods are
// in and the figures follow, more than can be reversed is said under the field
// and moves nothing, a correction is a movement back, the page offers nothing
// to a person who only looks or when the feature is off, and no payment is
// made by it (the sheet says so). At a phone and at a desk. A customer return
// of the Demo's sale comes back to a real place, once (#4173).
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/presentation/stock_movement_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The Demo's delivery of 54 mugs to the main store.
const _delivery = 'demo-stock-movement-3';

/// The Demo's returns, where the order names the pieces of every line.
class _NamedPieces extends DemoStockReversals {
  _NamedPieces(super._ledger);

  @override
  Future<Map<String, StockReversible>> reversible(String workspaceId, List<String> movementIds) async => {
    for (final MapEntry(:key, value: r) in (await super.reversible(workspaceId, movementIds)).entries)
      key: StockReversible(
        movementId: r.movementId,
        reason: r.reason,
        quantity: r.quantity,
        reversed: r.reversed,
        remaining: r.remaining,
        reversals: r.reversals,
        mayGoAgain: r.mayGoAgain,
        againWhole: true,
        againMost: r.againMost,
      ),
  };
}

class _World {
  /// [namedPieces]: the order names the pieces of its lines, so that a line is sent again whole or not at all.
  _World({bool namedPieces = false}) {
    ledger = DemoStockLedger('ws-1', config);
    reversals = namedPieces ? _NamedPieces(ledger) : DemoStockReversals(ledger);
  }

  final config = DemoStockConfigCommands('ws-1');
  late final DemoStockLedger ledger;
  late final DemoStockReversals reversals;
}

const _manage = {WorkspacePermission.viewStock, WorkspacePermission.manageStock};

Future<void> _open(
  WidgetTester tester,
  _World w,
  Size size, {
  Set<WorkspacePermission> held = _manage,
  bool on = true,
  String movement = _delivery,
}) async {
  await pumpApp(
    tester,
    StockMovementScreen(movementId: movement),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(w.ledger)),
      stockConfigCommandsProvider.overrideWithValue(w.config),
      stockReversalsProvider.overrideWithValue(w.reversals),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.stockManagement,
        if (on) WorkspaceFeature.stockReturns,
      }),
    ],
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tapOpen(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-open')));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('stock-reversal-open')));
  await _settle(tester);
}

Future<void> _choose(WidgetTester tester, String key, String text) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
  await tester.tap(find.text(text).last);
  await _settle(tester);
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('the delivery shows how much of it can still be reversed', (tester) async {
        final w = _World();
        await _open(tester, w, size);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversals')));
        expect(find.text(_en.stockReversalRemaining('54 pieces', '0')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-reversal-open')), findsOneWidget);
        expect(find.text(_en.stockReversalSupplierOpen), findsOneWidget);
      });

      testWidgets('a part goes back to its supplier from where the goods are, and the figures follow', (tester) async {
        final w = _World();
        await _open(tester, w, size);
        await _tapOpen(tester);
        expect(find.byKey(const ValueKey('stock-reversal-source')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-reversal-no-money')), findsOneWidget);
        await _choose(tester, 'stock-move-place', 'MAIN · Main store');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-quantity')), '4');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-main').text, '32');
        expect(w.ledger.movements.first.reason, 'return_out');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversals')));
        expect(find.text(_en.stockReversalRemaining('50 pieces', '4')), findsOneWidget);
        expect(find.textContaining(_en.stockReversalKindSupplier), findsOneWidget);
      });

      testWidgets('more than can be reversed is said under the field and moves nothing', (tester) async {
        final w = _World();
        await _open(tester, w, size);
        await _tapOpen(tester);
        await _choose(tester, 'stock-move-place', 'MAIN · Main store');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-quantity')), '55');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.stockReversalMoreThanRemains('54 pieces')), findsOneWidget);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-main').text, '36');
      });

      testWidgets('a movement of goods that are not there is refused whole and says so', (tester) async {
        final w = _World();
        await _open(tester, w, size);
        await _tapOpen(tester);
        await _choose(tester, 'stock-move-place', 'BRANCH · Branch shop');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-quantity')), '10');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.refusalStockNotEnough), findsOneWidget);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-branch').text, '0');
      });

      testWidgets('a person who only looks sees what was reversed and none of the actions', (tester) async {
        final w = _World();
        await _open(tester, w, size, held: {WorkspacePermission.viewStock});
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversals')));
        expect(find.byKey(const ValueKey('stock-reversals-remaining')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-reversal-open')), findsNothing);
      });

      testWidgets('with the feature off the page offers nothing', (tester) async {
        final w = _World();
        await _open(tester, w, size, on: false);
        expect(find.byKey(const ValueKey('stock-reversals')), findsNothing);
      });

      testWidgets('the sale is returned by its customer, to the shelf, and the figures follow', (tester) async {
        final w = _World();
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        expect(find.text(_en.stockReversalCustomerOpen), findsOneWidget);
        await _tapOpen(tester);
        expect(find.byKey(const ValueKey('stock-reversal-no-money')), findsOneWidget, reason: 'a customer return refunds nothing');
        await _choose(tester, 'stock-move-place', 'SHELF-A · Shelf A');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-quantity')), '1');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-note')), 'handle is chipped');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '11');
        expect(w.ledger.movements.first.reason, 'return_in');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversals')));
        expect(find.text(_en.stockReversalRemaining('1 piece', '1')), findsOneWidget);
        expect(find.textContaining(_en.stockReversalKindCustomer), findsOneWidget);
        expect(find.textContaining('handle is chipped'), findsOneWidget, reason: 'the sale says in which condition its goods came back');
        await _open(tester, w, size, movement: w.ledger.movements.first.id);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-movement-return-note')));
        expect(
          find.descendant(of: find.byKey(const ValueKey('stock-movement-return-note')), matching: find.text('handle is chipped')),
          findsOneWidget,
          reason: 'so does the movement by which they came',
        );
      });

      testWidgets('goods of an order are taken back only once it is said whether they are sent again', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        expect(find.text(_en.stockReversalAgainQuestion), findsOneWidget);
        expect(
          find.text('Mugs: 2 pieces, MAIN-SHELF-A · Shelf A → ${_en.invoicingColCustomer}'),
          findsOneWidget,
          reason: 'what moved, how much of it, from where and where to, each in its place',
        );
        await _choose(tester, 'stock-move-place', 'SHELF-A · Shelf A');
        await tester.enterText(find.byKey(const ValueKey('stock-reversal-quantity')), '1');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.stockReversalAgainMissing), findsOneWidget, reason: 'nothing is chosen in advance');
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10', reason: 'nothing moved');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await _settle(tester);
        expect(find.text(_en.stockReversalAgainMissing), findsNothing, reason: 'it is answered');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        final made = (await w.reversals.reversible('ws-1', ['demo-stock-movement-9']))['demo-stock-movement-9']!;
        expect(made.reversals.single.again, isTrue, reason: 'the answer goes with the return');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversals')));
        expect(find.text(_en.stockReversalAgainEntryYes), findsOneWidget, reason: 'and stands with it');
      });

      testWidgets('what the buyer accepted is not sent again: the form says how much may be, and refuses more', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        w.reversals.goodsGoAgain(room: (_) => ExactQuantity.parse('1'));
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        final accepted = _en.stockReversalAgainAccepted('1 piece');
        expect(find.text(accepted), findsOneWidget, reason: 'said before anything is typed');
        await _choose(tester, 'stock-move-place', 'SHELF-A · Shelf A');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(accepted), findsOneWidget, reason: 'as the problem of the answer, and not a second time');
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10', reason: 'nothing moved');
      });

      testWidgets('goods the buyer accepted meanwhile are refused in words, with the number', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        await _choose(tester, 'stock-move-place', 'SHELF-A · Shelf A');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-reversal-again-yes')));
        w.reversals.goodsGoAgain(room: (_) => ExactQuantity.parse('1'));
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.stockReversalAgainAccepted('1 piece')), findsOneWidget);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10');
      });

      testWidgets('goods the buyer accepted in full are not asked about: the matter is closed', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        w.reversals.goodsGoAgain(room: (_) => ExactQuantity.zero);
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        expect(find.text(_en.stockReversalAgainQuestion), findsNothing);
        expect(find.text(_en.stockReversalAgainAllAccepted), findsOneWidget);
      });

      testWidgets('a line with named pieces, accepted in part, is not said to be accepted in full', (tester) async {
        final w = _World(namedPieces: true);
        w.reversals.goodsGoAgain(may: (_) => true);
        w.reversals.goodsGoAgain(room: (_) => ExactQuantity.zero);
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        expect(find.text(_en.stockReversalAgainQuestion), findsNothing);
        expect(find.text(_en.stockReversalAgainAllAccepted), findsNothing);
        expect(find.text(_en.stockReversalAgainWholeAccepted), findsOneWidget);
      });

      testWidgets('an order closed meanwhile refuses in words, and the goods stay where they are', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        await _open(tester, w, size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        await _choose(tester, 'stock-move-place', 'SHELF-A · Shelf A');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-again-yes')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-reversal-again-yes')));
        w.reversals.goodsGoAgain(may: (_) => false);
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.stockReversalAgainClosed), findsOneWidget);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10');
      });

      testWidgets('a return whose goods are sent again is corrected no more once the order is cancelled', (tester) async {
        final w = _World();
        w.reversals.goodsGoAgain(may: (_) => true);
        final back = await w.reversals.makeReturn('ws-1', 'ret-1', StockReturnKind.customer, const [
          (lineId: 'line-1', sourceMovementId: 'demo-stock-movement-9', quantity: '1', locationId: 'demo-place-shelf', note: '', again: true),
        ], 'req-1');
        w.reversals.goodsGoAgain(may: (_) => false);
        await _open(tester, w, size, movement: back.movementIds.single);
        await _tapOpen(tester);
        expect(find.text(_en.stockReversalAgainQuestion), findsNothing, reason: 'a correction is not asked');
        await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
        await _settle(tester);
        expect(find.text(_en.stockReversalAgainNotCorrected), findsOneWidget);
        expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '11', reason: 'nothing moved');
      });

      testWidgets('goods whose order takes nothing more are not asked about', (tester) async {
        await _open(tester, _World(), size, movement: 'demo-stock-movement-9');
        await _tapOpen(tester);
        expect(find.text(_en.stockReversalAgainQuestion), findsNothing);
      });

      testWidgets('the opening is not reversed here', (tester) async {
        final w = _World();
        final opening = w.ledger.movements.where((m) => m.reason == 'opening').firstOrNull;
        if (opening == null) return;
        await _open(tester, w, size, movement: opening.id);
        expect(find.byKey(const ValueKey('stock-reversals')), findsNothing);
      });
    });
  }

  // #4173 -- the Demo's sale of two mugs from the shelf comes back from its customer to a real place, once, and
  // nothing else does: a refusal moves nothing.
  group('a customer return of the Demo sale', () {
    const sale = 'demo-stock-movement-9';
    StockReturnLineDraft line(String quantity, {String source = sale, String? to = 'demo-place-shelf'}) =>
        (lineId: 'line-1', sourceMovementId: source, quantity: quantity, locationId: to, note: '', again: null);
    Future<String?> refusal(Future<Object?> f) async {
      try {
        await f;
        return null;
      } on PostgrestException catch (e) {
        return e.code;
      }
    }

    test('one mug comes back to the shelf, a retry answers once, and what remains follows', () async {
      final w = _World();
      expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10', reason: '12 shelved less the 2 sold');
      final first = await w.reversals.makeReturn('ws-1', 'return-1', StockReturnKind.customer, [line('1')], 'req-1');
      final again = await w.reversals.makeReturn('ws-1', 'return-1', StockReturnKind.customer, [line('1')], 'req-1');
      expect(again, first);
      expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '11');
      final back = w.ledger.movements.first;
      expect((back.reason, back.fromLocationId, back.toLocationId, back.quantity.text), ('return_in', 'demo-place-customer', 'demo-place-shelf', '1'));
      final allows = (await w.reversals.reversible('ws-1', [sale]))[sale]!;
      expect((allows.reversed.text, allows.remaining.text, allows.reversals.single.kind), ('1', '1', 'customer'));
    });

    test('more than was sold, a delivery, or a place that holds nothing is refused whole, and moves nothing', () async {
      final w = _World();
      final before = w.ledger.movements.length;
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-1', StockReturnKind.customer, [line('3')], 'q-1')), DkCode.dkg17);
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-2', StockReturnKind.customer, [line('1', source: _delivery)], 'q-2')), DkCode.dkg18);
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-3', StockReturnKind.customer, [line('1', to: 'demo-place-loss')], 'q-3')), DkCode.dkg05);
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-4', StockReturnKind.customer, [line('1', to: 'demo-place-transit')], 'q-4')), DkCode.dkg05);
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-5', StockReturnKind.customer, [line('1', to: null)], 'q-5')), DkCode.dkg05);
      // the same holds for a supplier return: the goods leave from a place that can hold them
      const supplier = (lineId: 'line-1', sourceMovementId: _delivery, quantity: '1', locationId: 'demo-place-loss', note: '', again: null);
      expect(await refusal(w.reversals.makeReturn('ws-1', 'r-6', StockReturnKind.supplier, [supplier], 'q-6')), DkCode.dkg05);
      expect(w.ledger.movements.length, before, reason: 'nothing moved');
      expect(w.ledger.balance('demo-item-mugs', 'demo-place-shelf').text, '10');
    });
  });
}

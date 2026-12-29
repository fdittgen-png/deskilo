// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods a customer brings back are dated: today until another day is chosen, never later than today nor before they left. And
// goods whose return is corrected are with the customer again: where their invoice is cancelled that is said, with the way to
// the list.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart' show DemoStockPlace;
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/features/money/providers/invoice_by_id_provider.dart';
import 'package:deskilo/features/stock/domain/stock_ledger.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/presentation/stock_move_sheets.dart' show StockPickField;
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

import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _shelf = 'demo-place-shelf';
const _day = ValueKey('stock-reversal-day');

/// Lets the reads answer and what they open follow.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late DemoStockConfigCommands config;
  late DemoStockLedger ledger;
  late DemoStockReversals reversals;
  setUp(() {
    config = DemoStockConfigCommands('ws-1');
    ledger = DemoStockLedger('ws-1', config, () => kTestNow);
    reversals = DemoStockReversals(ledger);
  });

  /// Two mugs sold with invoice inv-1 ten days ago; answers the id of the movement.
  String sold() => ledger.core
      .post(
        StockPost(
          item: ledger.core.itemOf('demo-item-mugs')!,
          quantity: ExactQuantity.parse('2'),
          from: _shelf,
          to: DemoStockPlace.customer,
          reason: 'sale',
          causes: const {'invoice': 'inv-1'},
          at: kTestNow.subtract(const Duration(days: 10)),
        ),
      )
      .id;

  /// Those two mugs come back.
  Future<StockReturnResult> back(String sale, {DateTime? at, String id = 'ret-1'}) => reversals.makeReturn('ws-1', id, StockReturnKind.customer, [
    (lineId: 'line-$id', sourceMovementId: sale, quantity: '2', locationId: _shelf, note: '', again: null),
  ], 'req-$id', occurredAt: at);

  /// Opens the form over [movement]; its invoice is cancelled where [voided].
  Future<void> open(WidgetTester tester, String movement, {bool voided = true}) async {
    await pumpApp(
      tester,
      StockMovementScreen(movementId: movement),
      size: const Size(390, 844),
      overrides: [
        ...standardTestOverrides(),
        stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
        stockConfigCommandsProvider.overrideWithValue(config),
        stockReversalsProvider.overrideWithValue(reversals),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.stockManagement, WorkspaceFeature.stockReturns}),
        invoiceByIdProvider.overrideWith((ref, id) async => soldTo('m-1').copyWith(voidedAt: voided ? DateTime.utc(2026, 12, 20) : null)),
      ],
    );
    await _settle(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-open')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-reversal-open')));
    await _settle(tester);
  }

  /// Sends the form.
  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('stock-reversal-submit')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-reversal-submit')));
    await _settle(tester);
  }

  testWidgets('the day is today at first, and the chosen one is recorded', (tester) async {
    await open(tester, sold());
    final field = tester.widget<AppDateField>(find.byKey(_day));
    expect(field.value, field.last);
    final chosen = DateTime(field.last!.year, field.last!.month, field.last!.day - 3);
    field.onChanged((date: chosen, problem: null));
    tester.widget<StockPickField>(find.byType(StockPickField)).onPicked(_shelf);
    await tester.pump();
    await submit(tester);
    final made = ledger.movements.first;
    expect(made.reason, 'return_in');
    expect(DateTime.utc(chosen.year, chosen.month, chosen.day, 12).difference(made.occurredAt).inHours.abs(), lessThan(15));
  });

  testWidgets('a day to come is refused, and nothing moves', (tester) async {
    await open(tester, sold());
    tester.widget<StockPickField>(find.byType(StockPickField)).onPicked(_shelf);
    await tester.enterText(find.descendant(of: find.byKey(_day), matching: find.byType(EditableText)), '01012199');
    await submit(tester);
    expect(ledger.movements.first.reason, 'sale');
    expect(find.byKey(const ValueKey('stock-reversal-submit')), findsOneWidget);
  });

  test('the book refuses a moment to come and one before the goods left', () async {
    final sale = sold();
    for (final (id, at) in [
      ('late', kTestNow.add(const Duration(days: 1))),
      ('early', kTestNow.subtract(const Duration(days: 11))),
    ]) {
      await expectLater(back(sale, at: at, id: id), throwsA(isA<PostgrestException>()));
    }
    expect(ledger.movements.first.reason, 'sale');
  });

  test('goods a corrected return put back with the customer come back once more', () async {
    final first = await back(sold());
    final out = await reversals.makeReturn('ws-1', 'ret-2', StockReturnKind.correction, [
      (lineId: 'line-c', sourceMovementId: first.movementIds.single, quantity: '2', locationId: null, note: '', again: null),
    ], 'req-2');
    final again = await back(out.movementIds.single, id: 'ret-3');
    expect(again.remaining.isZero, isTrue);
  });

  testWidgets('correcting the return of a cancelled invoice says that the customer has the goods, with the way to the list', (tester) async {
    final made = await back(sold());
    await open(tester, made.movementIds.single);
    expect(find.byKey(_day), findsNothing, reason: 'a correction has no day of its own');
    await submit(tester);
    expect(ledger.movements.first.reason, 'correction');
    expect(find.text(_en.goodsOutAgain(soldTo('m-1').number)), findsOneWidget);
    expect(find.text(_en.goodsOutAgainShow), findsOneWidget);
  });

  testWidgets('correcting the return of an invoice that stands says nothing more', (tester) async {
    final made = await back(sold());
    await open(tester, made.movementIds.single, voided: false);
    await submit(tester);
    expect(ledger.movements.first.reason, 'correction');
    expect(find.text(_en.goodsOutAgainShow), findsNothing);
  });
}

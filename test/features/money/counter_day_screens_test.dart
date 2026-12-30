// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2, leaf 4) -- the Demo's counter day through its screens, on a phone, a tablet and a desk: at the till, goods
// whose card is declined are paid in cash instead, and a line the counter cannot price is refused in words with nothing
// sold; on the receipts, the morning's sale whose card answer was lost takes the terminal's answer and is completed once,
// and the morning's cash sale is corrected, its money given back and its goods taken back. Receipts, money and stock are
// then each added up from the book and agree.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _sale = 'demo-receipt-seed-1';
const _waiting = 'demo-receipt-seed-2';

/// The Demo shop's items, and one the counter has no price for: its line is refused by the server.
class _WithUnpriced extends DemoStockQueries {
  // ignore: use_super_parameters, the super parameter is private and cannot be named here
  _WithUnpriced(DemoStockLedger ledger) : super(ledger);

  @override
  Future<List<StockItem>> items(String workspaceId) async =>
      [...await super.items(workspaceId), const StockItem(id: 'demo-item-wrap', name: 'Gift wrap', unit: 'piece')];
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Brings [f] into the tree: the receipts list builds lazily, newest first, so an older receipt's act is scrolled to; a
/// field of an open sheet is scrolled to in the sheet, the last vertical list on the screen; a key of the till among the
/// keys, which stand above the basket on a phone.
Future<void> _reveal(WidgetTester tester, Finder f, {bool amongKeys = false}) async {
  if (f.evaluate().isNotEmpty) return;
  final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  final list = amongKeys ? find.descendant(of: find.byKey(const ValueKey('till-keys')), matching: lists) : lists.last;
  await tester.drag(list, const Offset(0, 20000));
  await tester.pump();
  await tester.scrollUntilVisible(f, 300, scrollable: list);
}

Future<void> _tap(WidgetTester tester, String key) async {
  // the last act's confirmation is read and gone, as it is for a cashier: on a phone it covers the bottom of the list
  if (find.byType(SnackBar).evaluate().isNotEmpty) {
    ScaffoldMessenger.of(tester.element(find.byType(SnackBar).first)).clearSnackBars();
    await _settle(tester);
  }
  final f = find.byKey(ValueKey(key));
  await _reveal(tester, f, amongKeys: key.startsWith('till-key-'));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await _reveal(tester, f);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// One set of overrides for both screens: the day's till and book are the same Demo till, and the app's provider scope
/// takes the second screen as an update of the first.
List<Override> _overrides(DemoTill till) => [
  ...standardTestOverrides(),
  stockQueriesProvider.overrideWithValue(_WithUnpriced(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')))),
  tillPortProvider.overrideWithValue(till),
  tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
  counterBookPortProvider.overrideWithValue(till),
  counterHangingPortProvider.overrideWithValue(till.hanging),
];

Future<void> _till(WidgetTester tester, DemoTill till, Size size) async {
  await pumpApp(tester, const TillRoute(), size: size, overrides: _overrides(till));
  await _settle(tester);
}

Future<void> _receipts(WidgetTester tester, DemoTill till, Size size) async {
  await pumpApp(tester, const CounterReceiptsScreen(workspaceId: 'ws-1'), size: size, overrides: _overrides(till));
  await _settle(tester);
}

void main() {
  // phone, tablet, desk
  for (final size in const [Size(390, 844), Size(820, 1180), Size(1440, 900)]) {
    testWidgets('the counter day at ${size.width.toInt()}: declined card paid in cash, a refused line, a recovered '
        'answer, a correction refunded and returned; receipts, money and stock agree', (tester) async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seed();

      // ── at the till ──
      await _till(tester, till, size);
      await _tap(tester, 'till-key-demo-item-milk');
      await _tap(tester, 'till-pay-card');
      await _tap(tester, 'till-card-refused');
      expect(find.byKey(const ValueKey('till-problem')), findsOneWidget, reason: 'the declined card is said');
      await _tap(tester, 'till-pay');
      await _tap(tester, 'till-cash-exact');
      expect(find.text(_en.tillReceiptNumber('R-00002')), findsOneWidget);
      await _tap(tester, 'till-next');

      await _tap(tester, 'till-key-demo-item-wrap');
      expect(find.byKey(const ValueKey('till-problem')), findsOneWidget, reason: 'a line the counter cannot price is refused in words');
      expect(find.byKey(const ValueKey('till-receipt')), findsNothing);
      expect((await till.book('ws-1')).issued.where((r) => r.isSale), hasLength(2), reason: 'nothing more was sold');

      // ── on the receipts ──
      await _receipts(tester, till, size);
      final open = (await till.book('ws-1')).byId(_waiting)!.openAuthorizations.single;
      await _tap(tester, 'counter-answer-${open.id}');
      await _tap(tester, 'counter-answer-accepted');
      await _type(tester, 'counter-answer-ref', 'T-881');
      await _tap(tester, 'counter-answer-submit');
      await _tap(tester, 'counter-finish-$_waiting');
      expect((await till.book('ws-1')).byId(_waiting)!.finalized, isTrue, reason: 'the recovered sale is completed once');
      expect(find.byKey(const ValueKey('counter-finish-$_waiting')), findsNothing);

      await _tap(tester, 'counter-correct-$_sale');
      await _type(tester, 'counter-correct-qty-$_sale-line-1', '1');
      await _type(tester, 'counter-correct-reason', 'spilt');
      await _tap(tester, 'counter-correct-submit');
      var credit = (await till.book('ws-1')).receipts.singleWhere((r) => r.isCorrection);
      await _tap(tester, 'counter-refund-${credit.id}');
      await _type(tester, 'counter-refund-amount', (credit.refundLeftMinor / 100).toStringAsFixed(2));
      await _tap(tester, 'counter-refund-submit');
      await _tap(tester, 'counter-return-${credit.id}');
      await _type(tester, 'counter-return-qty-${credit.lines.single.id}', '1');
      await _tap(tester, 'counter-return-submit');

      // ── the three sums, each from its own facts ──
      final book = await till.book('ws-1');
      credit = book.byId(credit.id)!;
      expect(credit.refundLeftMinor, 0);
      expect(credit.returned[credit.lines.single.id], '1');
      final sales = [for (final r in book.issued) if (r.isSale) r];
      final credits = [for (final r in book.issued) if (!r.isSale) r];
      final receipts = sales.fold<int>(0, (a, r) => a + r.totalMinor) - credits.fold<int>(0, (a, r) => a + r.totalMinor);
      final taken = [for (final r in sales) for (final t in r.tenders) if (t.state == 'accepted') t.amountMinor].fold<int>(0, (a, b) => a + b);
      final money = taken - credits.fold<int>(0, (a, r) => a + r.refundedMinor);
      expect(money, receipts, reason: 'the money kept is what the receipts say');
      final milkSold = [for (final r in sales) for (final l in r.lines) if (l.label == 'Oat milk') counterQuantityUnits(l.quantity)]
          .fold<int>(0, (a, b) => a + b);
      final milkBack = [for (final r in credits) for (final l in r.lines) if (l.label == 'Oat milk') counterQuantityUnits(r.returned[l.id] ?? '0')]
          .fold<int>(0, (a, b) => a + b);
      // the morning's two litres and the till's one, less the litre taken back
      expect(milkSold - milkBack, counterQuantityUnits('2'));
      expect(tester.takeException(), isNull);
    });
  }
}

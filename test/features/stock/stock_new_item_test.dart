// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4350, #4402: a NEW item from the Stock page, at a phone and a desk width: one sheet with a name, a price, a
// VAT rate, a unit, a barcode and a home place; saving is one command with one request id that makes the
// service, its stock settings and its home together or not at all, so a lost answer never makes a second item
// and a refusal leaves nothing. The mistakes the screen can see are said under their field and nothing is sent.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatSplit;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _en = AppLocalizationsEn();

const _rates = [(id: 'vat-std', label: 'Standard', percent: 20.0), (id: 'vat-red', label: 'Reduced', percent: 5.5)];

/// The services behind the form; only the arithmetic is asked of it here.
class _Creator implements StockServiceCreator {
  @override
  int beforeVat(int grossCents, double percent) => vatSplit(grossCents, percent).netCents;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Registry implements StockRegistry {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _main = StockPlaceConfig(id: 'p-main', revision: 1, kind: 'warehouse', code: 'MAIN', name: 'Main', barcode: null, parentId: null, active: true, virtual: false, addressPath: 'MAIN');

/// The server's one command (#4402): the item, its settings and its home together or not at all, answered by
/// request id.
class _Commands implements StockConfigCommands {
  final made = <NewStockItemDraft>[];
  final requests = <String>[];
  final _answers = <String, StockSaved>{};

  /// The next call is refused (nothing is made).
  bool refuseNext = false;

  /// The answer of the next call is lost after the item was made.
  bool loseNextAnswer = false;

  /// The item that has every barcode already; null while none has.
  StockCodeHolder? takenBy;

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft item, String requestId) async {
    requests.add(requestId);
    if (_answers[requestId] case final done?) return (id: done.id, revision: done.revision, replayed: true);
    if (takenBy case final holder?) throw StockConfigRefused('codes[0].code', StockRefusal.codeDuplicate, holder: holder);
    if (refuseNext) {
      refuseNext = false;
      throw const StockConfigRefused('home_location_id', StockRefusal.homeInvalid);
    }
    made.add(item);
    final saved = _answers[requestId] = (id: 'svc-${made.length}', revision: 2, replayed: false);
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw StateError('the answer was lost');
    }
    return saved;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Commands> _open(WidgetTester tester, Size size, {bool weighed = false, bool chargesVat = true, String? lastRate, Future<void> Function(String)? onOpenItem}) async {
  final commands = _Commands();
  final vat = StockFormRead<StockVatChoice>(() async => _rates);
  final places = StockFormRead<StockPlaceConfig>(() async => const [_main]);
  await vat.read();
  await places.read();
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('open'),
          onPressed: () => StockItemForm.show(
            context,
            StockItemSave(services: _Creator(), commands: commands, registry: _Registry(), workspaceId: 'ws-1'),
            StockItemFormSetup(
              vat: vat,
              places: places,
              separator: '-',
              currency: 'EUR',
              unit: weighed ? 'kg' : 'piece',
              units: pickableUnits(builtInUnits, unitsOn: false),
              chargesVat: chargesVat,
              lastRate: lastRate,
            ),
            onOpenItem: onOpenItem,
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await _frames(tester);
  return commands;
}

/// Frames enough for a sheet or an answer to arrive (bounded: no settling loop).
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps the control [key], brought into view first.
Future<void> _tapSeen(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await _frames(tester);
}

void main() {
  // whether two labels fit side by side is asked of the letters a person sees
  setUpAll(loadRealFonts);
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('5.00 at 20 % shows 4.17 before VAT, beside the rate; no control is lower than 48', (tester) async {
        await _open(tester, size);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '5.00');
        await _frames(tester);
        expect(find.text(_en.stockItemFormPriceVat), findsOneWidget);
        expect(find.textContaining('€4.17 before VAT'), findsOneWidget);
        final price = tester.getRect(find.byKey(const ValueKey('stock-new-item-price')));
        final rate = tester.getRect(find.byKey(const ValueKey('stock-new-item-vat')));
        expect(rate.left, greaterThanOrEqualTo(price.right), reason: 'side by side');
        for (final key in ['name', 'price', 'vat', 'unit', 'barcode', 'home', 'save']) {
          expect(tester.getSize(find.byKey(ValueKey('stock-new-item-$key'))).height, greaterThanOrEqualTo(48), reason: key);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a business that charges no VAT sees a price and no rate, and sends none', (tester) async {
        final commands = await _open(tester, size, chargesVat: false);
        expect(find.text(_en.servicesPrice), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-new-item-vat')), findsNothing);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made.single.vatRateId, isNull);
      });

      testWidgets('the rate of the last item made comes first', (tester) async {
        final commands = await _open(tester, size, lastRate: 'vat-red');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made.single.vatRateId, 'vat-red');
      });

      testWidgets('nothing is made without a name, and a price that is no number is said under its field', (tester) async {
        final commands = await _open(tester, size);
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(find.text(_en.stockItemNewNameRequired), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '1.2.3');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(find.text(_en.stockItemNewPriceInvalid), findsOneWidget);
        expect(commands.requests, isEmpty, reason: 'nothing is sent');
      });

      testWidgets('an empty price is asked for, and a typed 0 is free of charge', (tester) async {
        final commands = await _open(tester, size);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(find.text(_en.stockItemPriceAsk), findsOneWidget, reason: 'under the field');
        expect(commands.requests, isEmpty, reason: 'nothing is sent');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made.single.priceCents, 0, reason: 'a 0 somebody typed is a price');
      });

      testWidgets('a typed 4.50 is sent as four euros fifty', (tester) async {
        final commands = await _open(tester, size);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '4.50');
        await _tapSeen(tester, 'stock-new-item-save');
        final item = commands.made.single;
        expect((item.priceCents, item.sellable), (450, true));
      });

      testWidgets('an item that is only bought has no price field and is sent without one; on sale again it is asked for', (tester) async {
        final commands = await _open(tester, size);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Cleaning cloths');
        await _tapSeen(tester, 'stock-item-form-sold');
        expect(find.byKey(const ValueKey('stock-new-item-price')), findsNothing);
        await _tapSeen(tester, 'stock-item-form-sold');
        await _tapSeen(tester, 'stock-new-item-save');
        expect(find.text(_en.stockItemPriceAsk), findsOneWidget);
        await _tapSeen(tester, 'stock-item-form-sold');
        await _tapSeen(tester, 'stock-new-item-save');
        final item = commands.made.single;
        expect((item.sellable, item.purchasable, item.priceCents), (false, true, null));
      });

      testWidgets('the two switches stand under the name, one per row on a phone and side by side in a wide window', (tester) async {
        await _open(tester, size);
        final name = tester.getRect(find.byKey(const ValueKey('stock-new-item-name')));
        final sold = tester.getRect(find.byKey(const ValueKey('stock-item-form-sold')));
        final bought = tester.getRect(find.byKey(const ValueKey('stock-item-form-bought')));
        final price = tester.getRect(find.byKey(const ValueKey('stock-new-item-price')));
        expect(sold.top, greaterThanOrEqualTo(name.bottom));
        expect(price.top, greaterThanOrEqualTo(bought.bottom));
        size.width < 600 ? expect(bought.top, greaterThanOrEqualTo(sold.bottom)) : expect(bought.left, greaterThanOrEqualTo(sold.right));
      });

      testWidgets('a barcode in use names its item, "Open it" opens that one, and what was typed stays', (tester) async {
        final opened = <String>[];
        final commands = await _open(tester, size, onOpenItem: (id) async => opened.add(id));
        commands.takenBy = (id: 'i-2', name: 'Oat milk');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '2.50');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-barcode')), 'OAT-1');
        await _tapSeen(tester, 'stock-new-item-save');
        expect(find.text(_en.stockItemCodeTakenBy('Oat milk')), findsOneWidget);
        await _tapSeen(tester, 'stock-item-form-open-holder');
        expect(opened, ['i-2']);
        expect(find.text('Oat bar'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-barcode')), 'OAT-2');
        await _frames(tester);
        expect(find.byKey(const ValueKey('stock-item-form-open-holder')), findsNothing, reason: 'another code is another question');
        commands.takenBy = null;
        await _tapSeen(tester, 'stock-new-item-save');
        expect(commands.made.single.barcode, 'OAT-2');
      });

      testWidgets('a wrong last digit of a barcode is hinted at and never holds the save back; the unit says that it will stay', (tester) async {
        final commands = await _open(tester, size);
        expect(find.text(_en.stockItemFixedOnceMoved), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '2.50');
        final barcode = find.byKey(const ValueKey('stock-new-item-barcode'));
        for (final (code, hinted) in [('4006381333931', false), ('4006381333932', true), ('123456789', false), ('ABCDEFGH', false), ('4006381333932', true)]) {
          await tester.enterText(barcode, code);
          await _frames(tester);
          expect(find.text(_en.stockItemCodeCheckHint), hinted ? findsOneWidget : findsNothing, reason: code);
        }
        await _tapSeen(tester, 'stock-new-item-save');
        expect(commands.made.single.barcode, '4006381333932');
      });

      testWidgets('a business that sells by weight is proposed kilograms, any other pieces', (tester) async {
        final commands = await _open(tester, size, weighed: true);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Ham');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made.single.name, 'Ham');
        expect(commands.made.single.inventoryUnit, 'kg');
      });

      testWidgets('saving makes the service, its stock settings and its home in one command with one request id (#4402)', (tester) async {
        final commands = await _open(tester, size);
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '2,50');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-barcode')), '7612345678900');
        expect(find.text('MAIN'), findsOneWidget, reason: 'the only place is preset');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        final item = commands.made.single;
        expect(item.name, 'Oat bar');
        expect(item.priceCents, 250, reason: 'a price with a decimal comma, in minor units');
        expect(item.vatRateId, 'vat-std', reason: 'the default rate comes first');
        expect((item.inventoryUnit, item.barcode, item.homeLocationId), ('piece', '7612345678900', 'p-main'));
        expect(commands.requests, hasLength(1), reason: 'one command');
        expect(find.byKey(const ValueKey('stock-new-item-save')), findsNothing, reason: 'the sheet closes');
      });

      testWidgets('a refusal is said, nothing is made, and the next try is a new request that makes the item once', (tester) async {
        final commands = await _open(tester, size);
        commands.refuseNext = true;
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made, isEmpty, reason: 'a refused command leaves nothing');
        expect(find.text(_en.stockReasonHomeInvalid), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-new-item-save')), findsOneWidget, reason: 'the sheet stays open');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made, hasLength(1));
        expect(commands.requests.last, isNot(commands.requests.first), reason: 'a refusal was an answer: the next try is a new request');
      });

      testWidgets('a lost answer followed by a retry leaves one item: both calls carry the same request id', (tester) async {
        final commands = await _open(tester, size);
        commands.loseNextAnswer = true;
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-name')), 'Oat bar');
        await tester.enterText(find.byKey(const ValueKey('stock-new-item-price')), '0');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.made, hasLength(1), reason: 'the item was made, the answer was lost');
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _frames(tester);
        expect(commands.requests, hasLength(2));
        expect(commands.requests.last, commands.requests.first, reason: 'the retry is the same request');
        expect(commands.made, hasLength(1), reason: 'and the server made no second item');
      });
    });
  }
}

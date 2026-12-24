// SPDX-License-Identifier: AGPL-3.0-or-later
// #4545 -- the unit of a goods line is the one picker of every line: it offers the units the item converts from and nothing else (no
// "define a conversion", no "New unit…" inside a sale), and a unit picked takes the line at that unit's price.
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/unit_line_prices.dart';

const _mugs = InvoiceGoodsItem(id: 'item-mugs', name: 'Mugs', unit: 'piece');
const _piece = LineUnit(code: 'piece', label: 'Piece');
const _box = LineUnit(code: 'box', label: 'Box');
const _kg = LineUnit(code: 'kg', label: 'Kilogram');

class _World {
  final List<({String unit, int num, int den})> saved = [];
  bool refuse = false;
  List<LineUnit> converts = [_piece];
}

Future<_World> _pump(WidgetTester tester, StandaloneLineForm form, Size size, {bool canAdd = true, List<LineUnit> converts = const [_piece]}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final w = _World()..converts = converts;
  late BuildContext editor;
  VoidCallback rebuild = () {};
  final pricing = unitLinePrices(const {'box': '12', 'piece': '1'}, context: () => editor, changed: () => rebuild());
  addTearDown(pricing.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: 'FR', dayOf: (d) => d)),
        pickableUnitsProvider.overrideWith((ref, ws) => [_piece, _box, _kg]),
        itemOrderUnitsProvider.overrideWith(
          (ref, key) async => ItemOrderUnits(units: w.converts, saleUnit: 'piece', inventoryUnit: 'piece'),
        ),
        if (canAdd)
          itemConversionSaverProvider.overrideWith(
            (ref) => ({required workspaceId, required itemId, required unit, required factorNum, required factorDen}) async {
              if (w.refuse) return false;
              w.saved.add((unit: unit, num: factorNum, den: factorDen));
              w.converts = [...w.converts, if (unit == 'box') _box];
              return true;
            },
          ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, setState) {
                editor = c;
                rebuild = () => setState(() {});
                return StandaloneLineEditor(
                  index: 0,
                  form: form,
                  rates: const [],
                  goods: const [_mugs],
                  workspaceId: 'ws',
                  pricing: pricing,
                  onChanged: rebuild,
                  onRemove: null,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods')));
  await _settle(tester);
  await tester.tap(find.text('Mugs').last);
  await _settle(tester);
  return w;
}

/// Lets the menus and dialogs finish their animations and the pending saves complete.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _openPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods-unit-pick')));
  await _settle(tester);
}

void main() {
  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    group(label, () {
      testWidgets('the picker offers the units the item converts from, and no other unit of the business', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        await _pump(tester, form, size);
        expect(tester.takeException(), isNull);
        await _openPicker(tester);
        expect(find.text('Piece'), findsWidgets);
        expect(find.text('Box'), findsNothing, reason: 'a unit the item does not convert to is never offered as a unit: the invoice would refuse it');
        expect(find.text('Kilogram'), findsNothing);
        expect(find.text('Add a conversion…'), findsOneWidget, reason: 'for whoever may edit the item: the way to make it one');
        expect(find.text('New unit…'), findsNothing, reason: 'units are made on the Master data page');
      });

      testWidgets('a unit that converts is picked, and the line takes its price', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        await _pump(tester, form, size, converts: [_piece, _box]);
        await _openPicker(tester);
        await tester.tap(find.text('Box').last);
        await _settle(tester);
        expect(form.goodsUnit?.code, 'box');
        expect(form.price.text, '12.00', reason: 'the box\'s price follows the unit');
      });

      testWidgets('Add a conversion… asks which unit and how many pieces, saves it, and the line takes the unit at its price', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final w = await _pump(tester, form, size);
        await _openPicker(tester);
        await tester.tap(find.text('Add a conversion…').last);
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('line-unit-add-box')));
        await _settle(tester);
        expect(find.byKey(const ValueKey('goods-conversion-dialog')), findsOneWidget);
        await tester.enterText(find.descendant(of: find.byKey(const ValueKey('goods-conversion-factor')), matching: find.byType(EditableText)), '12');
        await tester.tap(find.byKey(const ValueKey('goods-conversion-save')));
        await _settle(tester);
        expect(w.saved, [(unit: 'box', num: 12, den: 1)]);
        expect(form.goodsUnit?.code, 'box');
        expect(form.price.text, '12.00');
      });

      testWidgets('cancelling the factor, or a refused save, leaves the line in pieces', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final w = await _pump(tester, form, size);
        await _openPicker(tester);
        await tester.tap(find.text('Add a conversion…').last);
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('line-unit-add-box')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('goods-conversion-cancel')));
        await _settle(tester);
        expect(w.saved, isEmpty);
        expect(form.goodsUnit?.code, 'piece');

        w.refuse = true;
        await _openPicker(tester);
        await tester.tap(find.text('Add a conversion…').last);
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('line-unit-add-box')));
        await _settle(tester);
        await tester.enterText(find.descendant(of: find.byKey(const ValueKey('goods-conversion-factor')), matching: find.byType(EditableText)), '12');
        await tester.tap(find.byKey(const ValueKey('goods-conversion-save')));
        await _settle(tester);
        expect(find.text('The conversion was not saved. The line keeps its unit.'), findsOneWidget);
        expect(form.goodsUnit?.code, 'piece');
      });

      testWidgets('without the right to edit the item there is no footer', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        await _pump(tester, form, size, canAdd: false);
        await _openPicker(tester);
        expect(find.text('Add a conversion…'), findsNothing);
      });
    });
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
// #4545 -- the unit of a goods line is the one picker of every line: it offers the units the item converts from and nothing else (no
// "define a conversion", no "New unit…" inside a sale), and a unit picked takes the line at that unit's price.
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _mugs = InvoiceGoodsItem(id: 'item-mugs', name: 'Mugs', unit: 'piece');
const _piece = LineUnit(code: 'piece', label: 'Piece');
const _box = LineUnit(code: 'box', label: 'Box');
const _kg = LineUnit(code: 'kg', label: 'Kilogram');

class _World {
  List<LineUnit> converts = [_piece, _box];
}

Future<_World> _pump(WidgetTester tester, StandaloneLineForm form, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final w = _World();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: 'FR', dayOf: (d) => d)),
        pickableUnitsProvider.overrideWith((ref, ws) => [_piece, _box, _kg]),
        itemOrderUnitsProvider.overrideWith(
          (ref, key) async => ItemOrderUnits(units: w.converts, saleUnit: 'piece', inventoryUnit: 'piece'),
        ),
        itemUnitPriceProvider.overrideWith((ref, key) async => switch (key.unit) {
          'box' => 1200,
          _ => 100,
        }),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, setState) => StandaloneLineEditor(
                index: 0,
                form: form,
                rates: const [],
                goods: const [_mugs],
                workspaceId: 'ws',
                onChanged: () => setState(() {}),
                onRemove: null,
              ),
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
        expect(find.text('Box'), findsWidgets);
        expect(find.text('Kilogram'), findsNothing, reason: 'a unit the item does not convert to is never offered: the invoice would refuse it');
        expect(find.text('New unit…'), findsNothing);
        expect(find.textContaining('set a conversion'), findsNothing);
      });

      testWidgets('picking the box takes the line in boxes at the box\'s price', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        await _pump(tester, form, size);
        await _openPicker(tester);
        await tester.tap(find.text('Box').last);
        await _settle(tester);
        expect(form.goodsUnit?.code, 'box');
        expect(form.price.text, '12.00', reason: 'the box\'s price follows the unit');
      });
    });
  }
}

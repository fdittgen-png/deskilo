// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4544 -- a goods line picks the variant of its item: the picker shows when the item has active variants (and not otherwise), the line
// sends `variant_id`, picking a variant with a price of its own takes that price while the field is empty or still the one this form
// filled in, a change of item drops the variant, and a quote line keeps the variant it was frozen with. At 390 and at 1440.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/customer_quote_lines.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_variant.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show invoicingBusinessProvider;
import 'package:deskilo/features/money/providers/item_variants_provider.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show invoiceLineFromSnapshot;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _mug = InvoiceGoodsItem(id: 'item-mug', name: 'Mug', unit: 'piece');
const _plain = InvoiceGoodsItem(id: 'item-plain', name: 'Plain mug', unit: 'piece');

const _red = LineVariant(id: 'v-red', label: 'Colour: Red', priceCents: 1250);
const _blue = LineVariant(id: 'v-blue', label: 'Colour: Blue');

/// The server's answer: the red mug has a price of its own, nothing else has one.
ConfiguredLinePrice _answer(LinePriceQuestion question) => question.variantId == 'v-red'
    ? const ConfiguredLinePrice(unitPrice: '12.5', price: LinePrice(LinePriceSource.list, listUnitPrice: '12.5'))
    : const ConfiguredLinePrice(price: LinePrice.none);

Future<BuildContext> _pump(WidgetTester tester, StandaloneLineForm form, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  VoidCallback rebuild = () {};
  final pricing = LinePricing(
    read: (question) async => _answer(question),
    document: () => (memberId: null, onDate: null, currency: null, discount: null),
    format: () => appFormatOf(context),
    currency: 'EUR',
    changed: () => rebuild(),
  );
  addTearDown(pricing.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        invoiceServicesProvider.overrideWith((ref, ws) async => const []),
        invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: 'FR', dayOf: (d) => d)),
        itemVariantsProvider.overrideWith((ref, key) async => key.itemId == 'item-mug' ? const [_red, _blue] : const <LineVariant>[]),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, setState) {
                context = c;
                rebuild = () => setState(() {});
                return StandaloneLineEditor(
                  index: 0,
                  form: form,
                  rates: const [],
                  goods: const [_mug, _plain],
                  workspaceId: 'ws',
                  pricing: pricing,
                  onChanged: () => setState(() {}),
                  onRemove: null,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  return context;
}

Future<void> _item(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    group(label, () {
      testWidgets('an item with variants shows the picker, none is chosen yet, and the item without variants shows none', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final context = await _pump(tester, form, size: size);
        expect(find.byKey(const ValueKey('standalone-line-0-variant')), findsNothing, reason: 'a free line has no variant');

        await _item(tester, 'Mug');
        expect(find.byKey(const ValueKey('standalone-line-0-variant')), findsOneWidget);
        expect(find.text('Pick the variant (required)'), findsOneWidget);
        expect(form.toLine(context).toWire().containsKey('variant_id'), isFalse, reason: 'none picked: the server will say it is missing');

        await _item(tester, 'Plain mug');
        expect(find.byKey(const ValueKey('standalone-line-0-variant')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the variant picked is sent, takes its own price while the price is empty, and goes when the item changes', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final context = await _pump(tester, form, size: size);
        await _item(tester, 'Mug');

        await tester.tap(find.byKey(const ValueKey('standalone-line-0-variant')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Colour: Red').last);
        await tester.pumpAndSettle();
        var wire = form.toLine(context).toWire();
        expect(wire['variant_id'], 'v-red');
        expect(wire['item_id'], 'item-mug');
        expect(form.price.text, '12.50', reason: 'the variant has a price of its own');

        // a variant without a price leaves what was typed
        await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '9,00');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('standalone-line-0-variant')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Colour: Blue').last);
        await tester.pumpAndSettle();
        expect(form.price.text, '9,00');
        expect(form.toLine(context).toWire()['variant_id'], 'v-blue');

        await _item(tester, 'Plain mug');
        wire = form.toLine(context).toWire();
        expect(wire.containsKey('variant_id'), isFalse, reason: 'a variant belongs to its item');
      });
    });
  }

  test('a line round-trips its variant, and a frozen quote line keeps it', () {
    const line = StandaloneLine(
      description: 'Mug',
      quantity: '2',
      unitCode: 'piece',
      unitLabel: 'piece',
      unitPrice: '10',
      supply: 'goods',
      itemId: 'item-mug',
      variantId: 'v-red',
    );
    final wire = line.toWire();
    expect(wire['variant_id'], 'v-red');
    expect(line.withVariant(null).toWire().containsKey('variant_id'), isFalse);
    expect(line.withGoods((itemId: 'item-other', tags: const [])).variantId, isNull, reason: 'another item drops the variant');
    expect(line.withGoods((itemId: 'item-mug', tags: const [])).variantId, 'v-red');
  });

  test('a sent quote line keeps the item and the variant it was frozen with, so the invoice made from it carries them', () {
    final frozen = frozenQuoteLine(
      invoiceLineFromSnapshot(const {
        'kind': 'goods',
        'label': 'Mug',
        'quantity': 1,
        'amount_cents': 1200,
        'vat_percent': 20,
        'commercial': {
          'version': 1,
          'line_id': 'L-1',
          'quantity': '2',
          'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'piece'},
          'unit_price': {'amount': '5', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
          'supply': 'goods',
          'item_ref': {'item_id': 'item-mug', 'variant_id': 'v-red'},
          'tax_facts': <String, Object?>{},
          'amounts': {'currency': 'EUR', 'net_minor': '1000', 'tax_minor': '200', 'gross_minor': '1200'},
        },
      }),
    );
    expect((frozen.itemId, frozen.variantId), ('item-mug', 'v-red'));
    expect(frozen.toWire()['variant_id'], 'v-red');
  });
}

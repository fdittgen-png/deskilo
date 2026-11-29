// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 (STK-17) -- shelf labels and price tags: the formats a device can print, what a label says of an item (its
// price per stock unit, its barcode), the A4 sheets in the format's grid, the bytes of a tag on the roll, and Print
// labels from the items at a phone's and a desk's width.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/stock/domain/item_labels.dart';
import 'package:deskilo/features/stock/domain/label_formats.dart';
import 'package:deskilo/features/stock/presentation/print_labels_sheet.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_geometry.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _milk = ItemLabelFacts(
  itemId: 'milk',
  name: 'Oat milk',
  priceMinor: 249,
  inventoryUnit: 'l',
  format: 'tag_58',
  codes: [
    ItemLabelCode(kind: 'own', code: 'MILK-1'),
    ItemLabelCode(kind: 'gtin', code: '4006381333931'),
  ],
);
const _wine = ItemLabelFacts(
  itemId: 'wine',
  name: 'Red wine',
  priceMinor: 900,
  inventoryUnit: 'l',
  saleUnit: 'bottle',
  saleFactorNum: 3,
  saleFactorDen: 4,
  format: 'shelf_a4_2x7',
  codes: [ItemLabelCode(kind: 'own', code: 'WINE-07')],
);
const _mug = ItemLabelFacts(itemId: 'mug', name: 'Mug', priceMinor: 1200, inventoryUnit: 'piece', formatLost: 'A4 big');

class _Labels implements StockLabels {
  _Labels(this.facts);

  final List<ItemLabelFacts> facts;

  @override
  Future<List<ItemLabelFacts>> items(String workspaceId, List<String> itemIds) async => [
    for (final f in facts)
      if (itemIds.contains(f.itemId)) f,
  ];
}

void main() {
  group('the formats', () {
    test('without a till printer only the sheets are offered; a 58 mm roll takes only the 58 mm tag, an 80 mm one both', () {
      List<String> ids(LabelDevice d) => [for (final f in labelFormatsFor(d)) f.id];
      expect(ids(const LabelDevice()), ['shelf_a4_2x7', 'shelf_a4_3x8']);
      expect(ids(const LabelDevice(rollMm: 58)), ['shelf_a4_2x7', 'shelf_a4_3x8', 'tag_58']);
      expect(ids(const LabelDevice(rollMm: 80)), ['shelf_a4_2x7', 'shelf_a4_3x8', 'tag_58', 'tag_80']);
      expect(labelFormatOf('A4 big'), isNull, reason: 'a text no format has is no format');
    });
  });

  group('what a label says', () {
    test('a GTIN prints as EAN-13; without one, the own code as Code 128; a wrong check digit is not an EAN', () {
      expect(_milk.barcode?.symbology, LabelSymbology.ean13);
      expect(_milk.barcode?.data, '4006381333931');
      expect(_wine.barcode?.symbology, LabelSymbology.code128);
      expect(_wine.barcode?.data, 'WINE-07');
      expect(_mug.barcode, isNull);
      expect(ean13Of('4006381333932'), isNull);
      expect(ean13Of('036000291452'), '0036000291452', reason: 'a UPC-A is an EAN-13 with a leading zero');
    });

    test('the price per stock unit comes from the sale unit and its factor, exactly; none where it sells by its stock unit', () {
      // a bottle of 3/4 l at 9.00: 12.00 a litre
      expect(_wine.unitPriceMinor, 1200);
      expect(_milk.unitPriceMinor, isNull);
      // three decimals: a third of a litre at 1.000 is 3.000 a litre
      const third = ItemLabelFacts(itemId: 't', name: 'T', priceMinor: 1000, inventoryUnit: 'l', saleUnit: 'third', saleFactorNum: 1, saleFactorDen: 3);
      expect(third.unitPriceMinor, 3000);
      // rounded half away from zero: 1.00 for 3/2 l is 0.6666... a litre
      const half = ItemLabelFacts(itemId: 'h', name: 'H', priceMinor: 100, inventoryUnit: 'l', saleUnit: 'jug', saleFactorNum: 3, saleFactorDen: 2);
      expect(half.unitPriceMinor, 67);
    });

    test('the read is taken as the server writes it', () {
      final f = ItemLabelFacts.fromJson({
        'item_id': 'a',
        'name': 'A',
        'price_minor': 5,
        'inventory_unit': 'kg',
        'sale_unit': null,
        'sale_factor_num': null,
        'sale_factor_den': null,
        'format': null,
        'format_lost': 'old',
        'codes': [
          {'kind': 'gtin', 'code': '4006381333931'},
        ],
      });
      expect(f.formatLost, 'old');
      expect(f.codes.single.kind, 'gtin');
    });
  });

  group('the sheet', () {
    Future<Uint8List> build(LabelFormat format, int count) => buildShelfLabelsPdf(
      format: format,
      labels: [for (var i = 0; i < count; i++) PrintedLabel(name: 'Item $i', price: '€1.00', barcode: const LabelBarcode.ean13('4006381333931'))],
      baseFont: pw.Font.helvetica(),
      boldFont: pw.Font.helveticaBold(),
    );

    test('fifteen labels in 2 × 7 are two pages; twenty-four in 3 × 8 are one', () async {
      final twoBySeven = labelFormatOf('shelf_a4_2x7')!;
      final threeByEight = labelFormatOf('shelf_a4_3x8')!;
      expect(shelfPagesOf(twoBySeven, 15), 2);
      expect(pageStreams(await build(twoBySeven, 15)), hasLength(2));
      expect(pageStreams(await build(threeByEight, 24)), hasLength(1));
      expect(pageStreams(await build(threeByEight, 25)), hasLength(2));
    });
  });

  group('the tag', () {
    test('a 58 mm tag is these bytes: the name, the price large, the unit price, the EAN-13, the cut', () {
      final bytes = encodeTags(const [
        TagPrint(name: 'Milk', price: '2.49', unitPrice: '1/l', barcode: '4006381333931', ean13: true),
      ], const EscposProfile(paperMm: 58));
      expect(bytes, [
        0x1B, 0x40, 0x1B, 0x74, 19, // initialise, code page 858
        0x1B, 0x61, 1, // centred
        0x1B, 0x45, 1, 0x1D, 0x21, 0, ...'Milk'.codeUnits, 0x0A, 0x1B, 0x45, 0, 0x1D, 0x21, 0,
        0x1B, 0x45, 1, 0x1D, 0x21, 0x11, ...'2.49'.codeUnits, 0x0A, 0x1B, 0x45, 0, 0x1D, 0x21, 0,
        0x1B, 0x45, 0, 0x1D, 0x21, 0, ...'1/l'.codeUnits, 0x0A,
        0x1D, 0x68, 60, 0x1D, 0x77, 2, 0x1D, 0x48, 2, 0x1D, 0x6B, 0x43, 13, ...'4006381333931'.codeUnits, 0x0A,
        0x1B, 0x64, 3, 0x1D, 0x56, 0x42, 3,
      ]);
    });

    test('a code that is no EAN prints as Code 128, code set B', () {
      final bytes = encodeTags(const [TagPrint(name: 'W', barcode: 'WINE-07')], const EscposProfile());
      final at = String.fromCharCodes(bytes).indexOf(String.fromCharCodes([0x1D, 0x6B, 0x49]));
      expect(at, greaterThan(0));
      expect(bytes.sublist(at + 3, at + 4 + 9), [9, 0x7B, 0x42, ...'WINE-07'.codeUnits]);
    });
  });

  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('Print labels on a $name', () {
      Future<({DemoReceiptPrinter printer, List<String> saved})> open(WidgetTester tester, {TillPrinterSettings? printer}) async {
        final roll = DemoReceiptPrinter();
        final saved = <String>[];
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => showPrintLabels(
                    context,
                    workspaceId: 'ws-1',
                    items: const [(id: 'milk', name: 'Oat milk'), (id: 'wine', name: 'Red wine'), (id: 'mug', name: 'Mug')],
                    selected: const {'milk'},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          size: size,
          overrides: [
            ...standardTestOverrides(),
            stockLabelsProvider.overrideWithValue(_Labels(const [_milk, _wine, _mug])),
            tillPrinterSettingsProvider.overrideWith((ref) async => printer ?? const TillPrinterSettings()),
            receiptSenderProvider.overrideWith((ref, settings) => roll),
            currentWorkspaceProvider.overrideWith(
              (ref) async => const Workspace(id: 'ws-1', name: 'Space', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x'),
            ),
            typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
              saved.add(fileName);
              return SavedFile('/tmp/$fileName');
            }),
            fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
          ],
        );
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        return (printer: roll, saved: saved);
      }

      Future<void> tap(WidgetTester tester, String key) async {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      testWidgets('without a till printer only sheets are offered; the cleared format is marked; a sheet is saved as a PDF', (tester) async {
        final run = await open(tester);
        expect(find.byKey(const ValueKey('print-labels-no-printer')), findsOneWidget);
        expect(find.text(_en.printLabelsChooseAgain('A4 big')), findsOneWidget);
        await tap(tester, 'print-labels-format');
        expect(find.text(_en.labelWithValue(_en.printLabelsFormatTag58, _en.printLabelsMediumRoll)), findsNothing);
        await tester.tap(find.text(_en.labelWithValue(_en.printLabelsFormatShelf2x7, _en.printLabelsMediumSheet)).last);
        await tester.pumpAndSettle();
        await tap(tester, 'print-labels-more-milk');
        expect(find.text(_en.printLabelsCopies(2)), findsOneWidget);
        await tap(tester, 'print-labels-preview');
        expect(find.byKey(const ValueKey('label-preview-sheet')), findsOneWidget);
        expect(find.text(_en.printLabelsPages(1)), findsOneWidget);
        await tap(tester, 'print-labels-print');
        expect(run.saved, ['deskilo-shelf-labels.pdf']);
        expect(run.printer.jobs, isEmpty);
      });

      testWidgets('on a 58 mm printer the tag is the default of the milk, the others are said to differ, and the tags print', (tester) async {
        final run = await open(tester, printer: const TillPrinterSettings(host: 'printer.local', paperMm: 58));
        await tap(tester, 'print-labels-tick-wine');
        expect(find.text(_en.printLabelsOtherFormats(1)), findsOneWidget, reason: 'the wine has a sheet format of its own');
        await tap(tester, 'print-labels-preview');
        expect(find.byKey(const ValueKey('label-preview-roll')), findsOneWidget);
        expect(find.byKey(const ValueKey('label-preview-tag-1')), findsOneWidget, reason: 'one tag for each ticked item');
        await tap(tester, 'print-labels-print');
        expect(run.printer.jobs, hasLength(1));
        expect(find.text(_en.printLabelsTagsSent(2)), findsOneWidget);
      });

      testWidgets('with nothing ticked nothing prints', (tester) async {
        await open(tester);
        await tap(tester, 'print-labels-tick-milk');
        expect(find.byKey(const ValueKey('print-labels-nothing')), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byKey(const ValueKey('print-labels-print'))).onPressed, isNull);
      });
    });
  }
}

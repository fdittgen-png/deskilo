// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A delivery's record and its printed note name the lots and pieces that left, line by line; goods without any print as they
// did before, byte for byte (the golden was written before the note knew them).
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/delivery_note_report.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart' show buildBandedLetterPdf;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/presentation/delivered_goods_words.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// What a note of milk and drills prints, as the letter and as the bands; [tracked] are the words under each line.
Future<String> _printed(Map<String, String> tracked) async {
  final delivery = GoodsDelivery(
    id: 'd1',
    deliveredAt: DateTime(2026, 12, 20),
    deliveredOn: DateTime(2026, 12, 19),
    lines: {'milk': ExactQuantity.parse('2'), 'drills': ExactQuantity.parse('2')},
  );
  final data = deliveryNoteReportData(
    delivery,
    goods: (
      document: (
        lines: [
          (lineId: 'milk', label: 'Milk 1 l', quantity: ExactQuantity.parse('5')),
          (lineId: 'drills', label: 'Drill', quantity: ExactQuantity.parse('2')),
        ],
        customerCodes: const {},
      ),
      tracked: tracked,
      credited: const {},
    ),
    deliveries: [delivery],
    heading: (
      source: 'BC-0001',
      customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
      issuedBy: 'Atelier du Port',
      purchaseOrder: '',
      letterhead: const {'workspace': 'Atelier du Port', 'workspace_address': '1 quai Sud'},
    ),
    format: (date: (day) => '${day.day}/${day.month}/${day.year}', quantity: (text) => text),
  );
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
  final xml = resolveLayoutXmlFor(template: InvoicePdfTemplate.empty, kindId: 'delivery_note', letterStandard: true, l10n: _en)!;
  final letter = await buildLayoutPdf(
    document: renderLayoutDocument(xml, data),
    data: data,
    documentTitle: 'note',
    pageLabel: 'Page',
    baseFont: font,
    boldFont: font,
  );
  final bands = await buildBandedLetterPdf(
    report: renderReportBands(bands: defaultBandsForDoc('delivery_note', _en), data: data)!,
    pageLabel: 'Page',
    documentTitle: 'note',
    baseFont: font,
    boldFont: font,
  );
  return [for (final pdf in [letter, bands]) pdfPageLines(Uint8List.fromList(pdf)).join('\n')].join('\n=====\n');
}

final _facts = DeliveryFacts(
  delivered: {
    'milk': [
      for (final (delivery, lot, quantity) in const [('d1', 'L7', '1'), ('d1', 'L7', '0.5'), ('d1', 'L8', '0.5'), ('d2', 'L9', '3')])
        DeliveredGoods(
          deliveryId: delivery,
          lot: lot,
          expiresOn: lot == 'L8' ? null : DateTime(2027, 1, 31),
          quantity: ExactQuantity.parse(quantity),
          unit: 'kg',
        ),
    ],
    'drills': [
      for (final tag in const ['A', 'B', null])
        DeliveredGoods(deliveryId: 'd1', tag: tag, quantity: ExactQuantity.parse('1'), unit: 'piece'),
    ],
  },
);

/// Answers two deliveries and what left on them; the facts are lost while [lost].
class _Port implements GoodsDeliveryPort {
  bool lost = false;

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async =>
      lost ? throw StateError('no connection') : _facts;

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [
    for (final (id, day) in const [('d1', 19), ('d2', 20)])
      GoodsDelivery(
        id: id,
        deliveredAt: DateTime(2026, 12, 20),
        deliveredOn: DateTime(2026, 12, day),
        lines: {'milk': ExactQuantity.parse('1')},
      ),
  ];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The record of milk and drills over [port].
Future<void> _record(WidgetTester tester, _Port port, Size size) async {
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: GoodsDeliverySection(
          workspaceId: 'ws-1',
          source: GoodsDeliverySource.order,
          sourceId: 'o-1',
          lines: [
            (lineId: 'milk', label: 'Milk 1 l', quantity: ExactQuantity.parse('5')),
            (lineId: 'drills', label: 'Drill', quantity: ExactQuantity.parse('2')),
          ],
          canDeliver: false,
        ),
      ),
    ),
    size: size,
    overrides: [...standardTestOverrides(), goodsDeliveryPortProvider.overrideWithValue(port)],
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('goods without lot or piece print as before', (tester) async {
    final printed = await tester.runAsync(() => _printed(const {}));
    final golden = File('test/features/money/goldens/delivery_note_untracked.txt');
    expect(printed, golden.readAsStringSync());
  });

  test('the words: a lot once with its day of expiry, pieces by their codes, nothing of another delivery', () {
    final format = (date: (DateTime day) => '${day.day}/${day.month}/${day.year}', quantity: (ExactQuantity left) => left.text);
    expect(deliveredGoodsWords(_en, format, _facts, 'd1'), {
      'milk': 'Lot L7, expires 31/1/2027: 1.5 kg; Lot L8: 0.5 kg',
      'drills': 'Pieces A, B',
    });
    expect(deliveredGoodsWords(_en, format, _facts, 'd2').keys, ['milk']);
    expect(deliveredGoodsWords(_en, format, const DeliveryFacts(), 'd1'), isEmpty);
  });

  testWidgets('the codes a customer has on each unit stand on no note', (tester) async {
    final format = (date: (DateTime day) => '${day.day}/${day.month}/${day.year}', quantity: (ExactQuantity left) => left.text);
    final coded = DeliveryFacts(
      delivered: _facts.delivered,
      unitCodes: {'drills': UnitCodesAsked(codesPerUnit: ExactQuantity.parse('1'))},
      deliveredUnitCodes: const {
        'drills': [DeliveredUnitCodes(deliveryId: 'd1', codes: ['THEIR-1', 'THEIR-2'])],
        'milk': [DeliveredUnitCodes(deliveryId: 'd1', codes: ['THEIR-3'])],
      },
    );
    final words = deliveredGoodsWords(_en, format, coded, 'd1');
    expect(words, deliveredGoodsWords(_en, format, _facts, 'd1'));
    final printed = await tester.runAsync(() => _printed(words));
    expect(printed, allOf(contains('Pieces A, B'), isNot(contains('THEIR'))));
  });

  testWidgets('the letter and the bands name them under their line, with the day of the delivery', (tester) async {
    final printed = await tester.runAsync(
      () => _printed(const {'milk': 'Lot L7, expires 31/1/2027: 2 kg', 'drills': 'Pieces A, B'}),
    );
    for (final paper in printed!.split('=====')) {
      expect(paper, contains('19/12/2026'));
      expect(paper, matches(RegExp(r'Milk 1 l.*Lot L7, expires 31/1/2027: 2 kg.*Drill.*Pieces A, B')));
    }
  });

  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    testWidgets('the record names them under the delivery they left on, at ${size.width.toInt()}', (tester) async {
      await _record(tester, _Port(), size);
      final first = tester.widget<Text>(find.byKey(const ValueKey('goods-delivery-facts-d1'))).data!;
      expect(first, contains('Milk 1 l · Lot L7, expires '));
      expect(first, contains('Drill · Pieces A, B'));
      final second = tester.widget<Text>(find.byKey(const ValueKey('goods-delivery-facts-d2'))).data!;
      expect(second, allOf(contains('Lot L9'), isNot(contains('L7'))));
    });
  }

  testWidgets('what left cannot be read: the record says so and asks again', (tester) async {
    final port = _Port()..lost = true;
    await _record(tester, port, const Size(390, 844));
    expect(find.byKey(const ValueKey('goods-delivery-facts-d1')), findsNothing);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
    port.lost = false;
    await tester.tap(find.descendant(of: find.byType(ReadFailureBanner), matching: find.bySubtype<ButtonStyleButton>()));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('goods-delivery-facts-d1')), findsOneWidget);
  });
}

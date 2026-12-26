// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer's codes on a quote or an order: the search of a line finds an article by what this customer calls it, and a
// scanned or typed code puts its article on a line, says what matched, and never guesses.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/standalone/document_composer.dart';
import 'package:deskilo/features/money/presentation/standalone/line_goods_field.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:deskilo/features/money/presentation/standalone/numbered_lines.dart';
import 'package:deskilo/features/money/providers/customer_item_code_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider;
import 'package:deskilo/features/stock/presentation/stock_scan_bar.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_customer_codes.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

final _en = AppLocalizationsEn();

/// An order being written, as its editor holds it.
class _Order extends StatefulWidget {
  const _Order({required this.draft, this.finds = true, this.customerOverride, this.beforePrice});

  final CommercialDocumentDraft draft;
  final bool finds;
  final Widget? customerOverride;

  /// Called whenever the prices ask what the document says; what it throws stops the line being started.
  final VoidCallback? beforePrice;

  @override
  State<_Order> createState() => _OrderState();
}

class _OrderState extends State<_Order> {
  /// The configured prices: 4.00 for one unit of anything, 40.00 for a box.
  late final _pricing = LinePricing(
    read: (question) async {
      final price = question.unit == 'box' ? '40' : '4';
      return ConfiguredLinePrice(unitPrice: price, price: LinePrice(LinePriceSource.list, listUnitPrice: price));
    },
    document: () {
      widget.beforePrice?.call();
      return (memberId: widget.draft.subject, onDate: null, currency: 'EUR', discount: null);
    },
    format: () => appFormatOf(context),
    currency: 'EUR',
    changed: redraw,
  );

  @override
  void dispose() {
    _pricing.close();
    super.dispose();
  }

  /// Draws the document again after a change, also one the test made.
  void redraw() => setState(() {});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      child: DocumentComposer(
        workspaceId: 'ws-1',
        draft: widget.draft,
        findsCustomerCodes: widget.finds,
        customerOverride: widget.customerOverride,
        words: const DocumentComposerWords(
          keyPrefix: 'order', customerHint: 'Choose', startLabel: 'From', startKey: 'from', endLabel: 'Until', endKey: 'until', referenceLabel: 'Reference',
        ),
        startShown: DateTime(2026, 12), // fixed-date-ok: only drawn
        endShown: null,
        locked: false,
        pricing: _pricing,
        onChanged: redraw,
      ),
    ),
  );
}

/// Opens [draft] in a business with [codes]; the person writes orders and does not see the stock.
Future<void> _open(
  WidgetTester tester,
  CommercialDocumentDraft draft,
  FakeCustomerCodes codes, {
  bool finds = true,
  Widget? customerOverride,
  Set<WorkspaceFeature> on = const {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement, WorkspaceFeature.billingCustomers},
  Size size = const Size(1280, 1800),
  double? textScale,
  VoidCallback? beforePrice,
}) async {
  addTearDown(draft.dispose);
  await pumpApp(
    tester,
    _Order(draft: draft, finds: finds, customerOverride: customerOverride, beforePrice: beforePrice),
    size: size,
    textScale: textScale,
    overrides: replacingOverrides(standardTestOverrides(), [
      customerItemCodesPortProvider.overrideWithValue(codes),
      enabledFeaturesSyncProvider.overrideWithValue(on),
      enabledFeatureKeysProvider.overrideWithValue({for (final f in on) f.name}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
      invoiceGoodsItemsProvider.overrideWith(
        (ref, _) async => const [
          InvoiceGoodsItem(id: 'i-beans', name: 'Beans', unit: 'kg'),
          InvoiceGoodsItem(id: 'i-mugs', name: 'Mugs', unit: 'piece'),
          InvoiceGoodsItem(id: 'i-cloths', name: 'Cleaning cloths', unit: 'piece', sellable: false),
        ],
      ),
      itemOrderUnitsProvider.overrideWith(
        (ref, key) async => key.itemId == 'i-mugs'
            ? const ItemOrderUnits(units: [LineUnit(code: 'piece'), LineUnit(code: 'box')], saleUnit: 'box', inventoryUnit: 'piece')
            : const ItemOrderUnits(units: [LineUnit(code: 'kg')], saleUnit: 'kg', inventoryUnit: 'kg'),
      ),
    ]),
  );
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses the control [key] and waits for what it opens or does.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Searches the open list of articles for [text].
Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(_key('line-goods-search'), text);
  await tester.pumpAndSettle();
}

/// Reads [code] as a keyboard reader does: the characters, then Enter.
Future<void> _scan(WidgetTester tester, String code) async {
  await tester.enterText(_key('order-code'), code);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// What stands in the field for codes.
String _typed(WidgetTester tester) =>
    tester.widget<EditableText>(find.descendant(of: _key('order-code'), matching: find.byType(EditableText))).controller.text;

/// What each line of [draft] sells: article, variant, unit and quantity.
List<(String?, String?, String?, String)> _lines(CommercialDocumentDraft draft) => [
  for (final l in draft.lines) (l.itemId, l.variantId, l.goodsUnit?.code, l.quantityField.text),
];

/// A document for Atelier Lumi with one empty line.
CommercialDocumentDraft _forLumi() => CommercialDocumentDraft()..subject = 'c-lumi';

/// The codes of two customers, on different articles.
FakeCustomerCodes _codes() => FakeCustomerCodes([
  customerCode('ART-1'),
  customerCode('ART-1', customerId: 'c-nord', customerName: 'Bureau Nord', article: beans),
  customerCode('OLD-1', active: false),
]);

void main() {
  group('the search of a line', () {
    testWidgets('finds an article by the code of this customer, and another by the same code of another one', (tester) async {
      for (final (customer, found, hidden) in [('c-lumi', 'i-mugs', 'i-beans'), ('c-nord', 'i-beans', 'i-mugs')]) {
        final draft = CommercialDocumentDraft()..subject = customer;
        await _open(tester, draft, _codes());
        await _press(tester, 'standalone-line-0-goods');
        expect(find.byType(LineGoodsList), findsOneWidget);
        await _search(tester, 'art-1');
        expect(_key('line-goods-$found'), findsOneWidget);
        expect(_key('line-goods-$hidden'), findsNothing);
        expect(find.descendant(of: _key('line-goods-$found'), matching: find.text('ART-1')), findsOneWidget);
        await _press(tester, 'line-goods-$found');
        expect(draft.lines.single.itemId, found);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('without a customer it finds by name only; a code no longer used finds nothing', (tester) async {
      for (final (customer, code) in [(null, 'ART-1'), ('c-lumi', 'OLD-1')]) {
        await _open(tester, CommercialDocumentDraft()..subject = customer, _codes());
        await _press(tester, 'standalone-line-0-goods');
        await _search(tester, code);
        expect(find.text(_en.customerCodeSearchNone), findsOneWidget);
        await _search(tester, 'mug');
        expect(_key('line-goods-i-mugs'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('a scanned or typed code', () {
    testWidgets('fills the empty line, then adds one, and says what matched', (tester) async {
      final codes = _codes()
        ..meanings.addAll({
          'OWN': const CodeMeaning(code: 'OWN', matchedBy: CodeMatch.ownCode, article: beans),
          'TAG': const CodeMeaning(code: 'TAG', matchedBy: CodeMatch.sgtin, article: mugs, variant: (id: 'v-blue', label: 'Blue')),
          'ART-1': const CodeMeaning(code: 'ART-1', matchedBy: CodeMatch.customerCode, article: mugs, unit: 'box'),
        });
      final draft = _forLumi();
      await _open(tester, draft, codes);
      for (final (code, said) in [
        ('OWN', _en.customerCodeScanTaken('Beans', _en.customerCodeMatchOwn)),
        ('TAG', _en.customerCodeScanTaken('Mugs · Blue', _en.customerCodeMatchTag)),
        ('ART-1', _en.customerCodeScanTaken('Mugs', _en.customerCodeMatchCustomer('Atelier Lumi'))),
      ]) {
        await _scan(tester, code);
        expect(find.text(said), findsOneWidget);
        expect(_typed(tester), isEmpty);
      }
      expect(_lines(draft), [
        ('i-beans', null, 'kg', '1'),
        // the unit the code is on, not the one the article is usually sold in
        ('i-mugs', 'v-blue', 'piece', '1'),
        ('i-mugs', null, 'box', '1'),
      ]);
      expect(codes.asked.map((a) => a.customerId).toSet(), {'c-lumi'});
    });

    testWidgets('gets the price of its unit, the one a choice by hand gets', (tester) async {
      final codes = _codes()
        ..meanings.addAll({
          'BOX': const CodeMeaning(code: 'BOX', matchedBy: CodeMatch.unitCode, article: mugs, unit: 'box'),
          'ONE': const CodeMeaning(code: 'ONE', matchedBy: CodeMatch.ownCode, article: mugs),
        });
      final draft = _forLumi();
      await _open(tester, draft, codes);
      await _press(tester, 'standalone-line-0-goods');
      await _press(tester, 'line-goods-i-mugs');
      final byHand = draft.lines.single.price.text;
      expect(byHand, isNotEmpty);
      draft.lines.single.sell(null);
      await _scan(tester, 'BOX');
      await _scan(tester, 'ONE');
      final scanned = {for (final l in draft.lines) l.goodsUnit?.code: l.price.text};
      // by hand the article starts in its sale unit, the box
      expect(scanned['box'], byHand);
      expect(scanned['piece'], isNot(anyOf(isEmpty, byHand)));
    });

    testWidgets('of an article on the document leads to its line and changes nothing', (tester) async {
      final codes = _codes()..meanings['OWN'] = const CodeMeaning(code: 'OWN', matchedBy: CodeMatch.ownCode, article: beans);
      final draft = _forLumi()..startNumbering(10);
      await _open(tester, draft, codes, size: const Size(1280, 500));
      await _scan(tester, 'OWN');
      draft.lines.single.quantityField.text = '4';
      await _scan(tester, 'OWN');
      expect(find.text(_en.customerCodeScanAlready('Beans', draft.lines.single.lineNo.text)), findsOneWidget);      expect(_lines(draft), [('i-beans', null, 'kg', '4')]);
      expect(tester.getTopLeft(_key('order-line-editor-0')).dy, inInclusiveRange(0, 500));
    });

    testWidgets('unknown, not on sale or not looked up: said, and kept in the field', (tester) async {
      final codes = _codes()
        ..meanings.addAll({
          'GONE': const CodeMeaning(code: 'GONE', matchedBy: CodeMatch.ownCode, article: CodeArticle(id: 'i-x', name: 'Lamp')),
          // read with the stock, but "I sell this" is off
          'OFF': const CodeMeaning(
            code: 'OFF', matchedBy: CodeMatch.ownCode, article: CodeArticle(id: 'i-cloths', name: 'Cleaning cloths', unit: 'piece'),
          ),
          'DOWN': StateError('down'),
        });
      final draft = _forLumi();
      await _open(tester, draft, codes);
      for (final (code, said) in [
        ('X-1', _en.customerCodeScanUnknown('X-1')),
        ('GONE', _en.customerCodeScanNotSold('Lamp')),
        ('OFF', _en.customerCodeScanNotSold('Cleaning cloths')),
        ('DOWN', _en.customerCodeScanFailed),
      ]) {
        await _scan(tester, code);
        expect(find.text(said), findsOneWidget);
        expect(_typed(tester), code);
      }
      expect(draft.lines.single.isUntouched, isTrue);
    });

    testWidgets('that fails while its line is started says so, and the next one still lands', (tester) async {
      final codes = _codes()
        ..meanings.addAll({
          'BAD': const CodeMeaning(code: 'BAD', matchedBy: CodeMatch.ownCode, article: beans),
          'ART-1': const CodeMeaning(code: 'ART-1', matchedBy: CodeMatch.customerCode, article: mugs),
        });
      final draft = _forLumi();
      var fails = true;
      await _open(tester, draft, codes, beforePrice: () {
        // the first question about a price once the article stands on its line
        if (!fails || !draft.lines.any((l) => l.itemId == 'i-beans')) return;
        fails = false;
        throw StateError('the line could not be started');
      });
      await _scan(tester, 'BAD');
      expect(fails, isFalse);
      expect(find.text(_en.customerCodeScanFailed), findsOneWidget);
      await _scan(tester, 'ART-1');
      expect(codes.asked.map((a) => a.code), ['BAD', 'ART-1']);
      expect(_lines(draft).last, ('i-mugs', null, 'piece', '1'));
      expect(find.text(_en.customerCodeScanTaken('Mugs', _en.customerCodeMatchCustomer('Atelier Lumi'))), findsOneWidget);
    });

    testWidgets('that fits two articles names both and takes the one the person chooses', (tester) async {
      final codes = _codes()
        ..meanings['GIFT'] = const CustomerCodeAmbiguous('GIFT', [
          (article: CodeArticle(id: 'i-beans', name: 'Beans'), variant: null, unit: null),
          (article: CodeArticle(id: 'i-mugs', name: 'Mugs'), variant: null, unit: 'box'),
        ]);
      final draft = _forLumi();
      await _open(tester, draft, codes);
      await _scan(tester, 'GIFT');
      expect(find.text(_en.customerCodeScanTwo('GIFT')), findsOneWidget);
      expect(draft.lines.single.isUntouched, isTrue, reason: 'nothing is chosen for the person');
      expect(find.descendant(of: _key('order-code-choice-0'), matching: find.text('Beans')), findsOneWidget);
      await _press(tester, 'order-code-choice-1');
      expect(_lines(draft), [('i-mugs', null, 'box', '1')]);
      expect(_key('order-code-two'), findsNothing);
      expect(_typed(tester), isEmpty);
    });

    testWidgets('waits for the customer, and says so', (tester) async {
      final codes = _codes();
      await _open(tester, CommercialDocumentDraft(), codes);
      expect(find.text(_en.customerCodeScanCustomerFirst), findsOneWidget);
      expect(tester.widget<TextField>(find.descendant(of: _key('order-code'), matching: find.byType(TextField))).enabled, isFalse);
      expect(codes.reads, 0);
    });
  });

  testWidgets('the camera and the tag reader hand their codes to the same field, also without the right to see the stock', (tester) async {
    const on = {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement, WorkspaceFeature.billingCustomers, WorkspaceFeature.stockScanning};
    final codes = _codes()
      ..meanings.addAll({
        'OWN': const CodeMeaning(code: 'OWN', matchedBy: CodeMatch.ownCode, article: beans),
        'E280': const CodeMeaning(code: 'E280', matchedBy: CodeMatch.tag, article: mugs),
      });
    final draft = _forLumi();
    await _open(tester, draft, codes, on: on);
    expect(_key('stock-scan-camera'), findsOneWidget);
    tester.widget<StockScanBar>(find.byType(StockScanBar)).feed
      ..scan('OWN')
      ..readTag('e280');
    await tester.pumpAndSettle();
    expect(_lines(draft), [('i-beans', null, 'kg', '1'), ('i-mugs', null, 'piece', '1')]);
    expect(find.text(_en.customerCodeScanTaken('Mugs', _en.customerCodeMatchTag)), findsOneWidget);
    expect(_key('stock-scan-place'), findsNothing);
  });

  testWidgets('off, without the stock, on an invoice and for a customer entered on the order there is no field', (tester) async {
    const all = {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement, WorkspaceFeature.billingCustomers};
    for (final (on, finds, entered) in [
      ({...all}..remove(WorkspaceFeature.customerItemCodes), true, null),
      ({...all}..remove(WorkspaceFeature.stockManagement), true, null),
      (all, false, null),
      (all, true, const Text('One-time')),
    ]) {
      final codes = _codes();
      await _open(tester, _forLumi(), codes, on: on, finds: finds, customerOverride: entered);
      expect(_key('order-code'), findsNothing);
      expect(codes.reads, 0);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('the field and the choice hold at $width px with larger text', (tester) async {
      final codes = _codes()
        ..meanings['GIFT'] = const CustomerCodeAmbiguous('GIFT', [
          (article: beans, variant: null, unit: null),
          (article: CodeArticle(id: 'i-mugs', name: 'Mugs with a very long name for a small telephone'), variant: null, unit: 'box'),
        ]);
      await _open(tester, _forLumi(), codes, size: Size(width, 1800), textScale: 1.3);
      await _scan(tester, 'GIFT');
      expect(tester.takeException(), isNull);
      expect(tester.getRect(_key('order-code-choice-1')).right, lessThanOrEqualTo(width));
      expect(tester.getRect(_key('order-code')).right, lessThanOrEqualTo(width));
    });
  }
}

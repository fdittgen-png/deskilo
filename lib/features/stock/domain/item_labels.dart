// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 (STK-17) -- what a shelf label or a price tag of an item says, from the item's own values as the server reads
// them (`stock_label_items_v1`, 1008): its name, the gross price of its sale unit as the till sells it, the price per
// stock unit (kg, l, piece) where it sells by another unit, and its barcode (its GTIN as EAN-13 when it is one, else
// its code as Code 128). Then the A4 sheet of labels as a PDF. Pure like the other documents (ADR 0007): the words and
// amounts are formatted by the caller, the fonts are handed in.
import 'dart:typed_data';

import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'label_formats.dart';
import 'stock_config.dart' show StockCodeDraft;

/// One code of an item, as `item_codes` keeps it.
class ItemLabelCode {
  const ItemLabelCode({required this.kind, required this.code});

  /// `gtin` or `own`.
  final String kind;
  final String code;
}

/// The codes a label may print, in the server's order: the GTINs first, then the own codes of the inventory unit.
List<ItemLabelCode> itemLabelCodesOf(Iterable<StockCodeDraft> codes) => [
  for (final c in codes.where((c) => c.kind == 'gtin')) ItemLabelCode(kind: c.kind, code: c.code),
  for (final c in codes.where((c) => c.kind == 'own' && c.unit == null)) ItemLabelCode(kind: c.kind, code: c.code),
];

/// One item as the label read returns it.
class ItemLabelFacts {
  const ItemLabelFacts({
    required this.itemId,
    required this.name,
    required this.priceMinor,
    required this.inventoryUnit,
    this.saleUnit,
    this.saleFactorNum,
    this.saleFactorDen,
    this.format,
    this.formatLost,
    this.codes = const [],
  });

  final String itemId;
  final String name;

  /// The gross price of one sale unit (of the stock unit when the item has no sale unit), in minor units; null when
  /// the item has no price.
  final int? priceMinor;
  final String inventoryUnit;

  /// The unit the item sells by when it is not its stock unit (a bottle, a pack), and how many stock units one holds.
  final String? saleUnit;
  final int? saleFactorNum;
  final int? saleFactorDen;

  /// The format in force: its own, else its group's; null when none is set.
  final String? format;

  /// The text a format was before it was cleared by the upgrade (no format had that name); null when there is none.
  final String? formatLost;
  final List<ItemLabelCode> codes;

  factory ItemLabelFacts.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_label_items_v1');
    return ItemLabelFacts(
      itemId: r.string('item_id'),
      name: r.string('name'),
      priceMinor: r.intOrNull('price_minor'),
      inventoryUnit: r.string('inventory_unit'),
      saleUnit: r.stringOrNull('sale_unit'),
      saleFactorNum: r.intOrNull('sale_factor_num'),
      saleFactorDen: r.intOrNull('sale_factor_den'),
      format: r.stringOrNull('format'),
      formatLost: r.stringOrNull('format_lost'),
      codes: [
        for (final code in r.list('codes').map((c) => JsonReader.of(c, context: 'stock_label_items_v1.codes')))
          ItemLabelCode(kind: code.string('kind'), code: code.string('code')),
      ],
    );
  }

  /// Whether the item sells by a unit other than its stock unit, with a factor to it.
  bool get sellsByOtherUnit => saleUnit != null && saleUnit != inventoryUnit && (saleFactorNum ?? 0) > 0 && (saleFactorDen ?? 0) > 0;

  /// The price of one stock unit, in minor units, rounded half away from zero; null when the item sells by its stock
  /// unit (the price says it already) or has no price.
  int? get unitPriceMinor {
    final price = priceMinor;
    if (price == null || !sellsByOtherUnit) return null;
    // one sale unit holds num/den stock units: a stock unit costs price * den / num
    final numerator = BigInt.from(price) * BigInt.from(saleFactorDen!);
    final denominator = BigInt.from(saleFactorNum!);
    final twice = numerator.abs() * BigInt.two + denominator;
    final rounded = twice ~/ (denominator * BigInt.two);
    return (numerator.isNegative ? -rounded : rounded).toInt();
  }

  /// The barcode its labels carry; null when the item has no code.
  LabelBarcode? get barcode {
    for (final c in codes) {
      if (c.kind == 'gtin') {
        final ean = ean13Of(c.code);
        return ean == null ? LabelBarcode.code128(c.code) : LabelBarcode.ean13(ean);
      }
    }
    for (final c in codes) {
      if (c.kind == 'own') return LabelBarcode.code128(c.code);
    }
    return null;
  }
}

/// #4523 -- the port the labels read through: what [itemIds] of [workspaceId] print. The Demo answers from its own
/// items; a refusal arrives as the stock's typed failure.
abstract interface class StockLabels {
  Future<List<ItemLabelFacts>> items(String workspaceId, List<String> itemIds);
}

/// The symbology of a label's barcode.
enum LabelSymbology { ean13, code128 }

/// A barcode: its symbology and what it carries.
class LabelBarcode {
  const LabelBarcode.ean13(this.data) : symbology = LabelSymbology.ean13;

  const LabelBarcode.code128(this.data) : symbology = LabelSymbology.code128;

  final LabelSymbology symbology;
  final String data;
}

/// [gtin] as the 13 digits of an EAN-13 (a 12-digit UPC-A with its leading zero), when its check digit is right;
/// null otherwise.
@visibleForTesting
String? ean13Of(String gtin) {
  final digits = gtin.length == 12 ? '0$gtin' : gtin;
  if (!RegExp(r'^[0-9]{13}$').hasMatch(digits)) return null;
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final d = digits.codeUnitAt(i) - 0x30;
    sum += i.isEven ? d : d * 3;
  }
  final check = (10 - sum % 10) % 10;
  return check == digits.codeUnitAt(12) - 0x30 ? digits : null;
}

/// One label as it prints: every word and amount already in the reader's language and the business's currency.
class PrintedLabel {
  const PrintedLabel({required this.name, this.price = '', this.unitPrice = '', this.text = '', this.barcode});

  /// The label of one unit of a delivery: the item's [name] and the customer's [code], as a barcode where [format] holds it,
  /// else as text. It bears no price.
  factory PrintedLabel.ofUnit(LabelFormat format, {required String name, required String code}) =>
      holdsCode128(format, code) ? PrintedLabel(name: name, barcode: LabelBarcode.code128(code)) : PrintedLabel(name: name, text: code);

  final String name;

  /// The gross price, for instance `2,49 €`; empty when the item has none.
  final String price;

  /// The price per stock unit, for instance `3,32 € / l`; empty when the format or the item has none.
  final String unitPrice;

  /// A code no barcode on this label holds; empty when there is none.
  final String text;
  final LabelBarcode? barcode;
}

/// Whether a label of [format] holds [code] as a readable Code 128: printable ASCII alone, and short enough that the bars
/// keep a width a scanner reads (0.19 mm on a sheet). A roll of either width prints 192 modules, and its printer prints
/// nothing at all for a longer one.
@visibleForTesting
bool holdsCode128(LabelFormat format, String code) {
  if (!RegExp(r'^[\x20-\x7e]+$').hasMatch(code)) return false;
  final modules = 11 * code.length + 35;
  if (format.medium == LabelMedium.thermalRoll) return modules <= 192;
  return modules * 0.19 <= _barcodeWidthOf(format, format.widthMm * PdfPageFormat.mm) / PdfPageFormat.mm;
}

/// The width of a sheet label's barcode, in points, on a label [w] points wide.
double _barcodeWidthOf(LabelFormat format, double w) => w - 10 - (_isSmall(format) ? 20 : 30);

/// Whether a sheet label is low, so that its words are set smaller.
bool _isSmall(LabelFormat format) => format.heightMm < 36;

/// [text] in lines short enough for a sheet label: a code without spaces would not wrap by itself.
String _wrapped(String text) => [
  for (var at = 0; at < text.length; at += 30) text.substring(at, at + 30 < text.length ? at + 30 : text.length),
].join('\n');

/// The labels of [labels] on A4 pages in [format]'s grid: [LabelFormat.perPage] to a page, as many pages as needed.
Future<Uint8List> buildShelfLabelsPdf({
  required LabelFormat format,
  required List<PrintedLabel> labels,
  required pw.Font baseFont,
  required pw.Font boldFont,
}) async {
  assert(format.medium == LabelMedium.a4Sheet, 'a tag prints on the till printer');
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: baseFont, bold: boldFont),
  );
  const page = PdfPageFormat.a4;
  final w = format.widthMm * PdfPageFormat.mm;
  final h = format.heightMm * PdfPageFormat.mm;
  // the grid centred on the page: what is left over is the margin
  final marginX = (page.width - w * format.columns) / 2;
  final marginY = (page.height - h * format.rows) / 2;
  for (var p = 0; p < shelfPagesOf(format, labels.length); p++) {
    final chunk = labels.skip(p * format.perPage).take(format.perPage).toList();
    document.addPage(
      pw.Page(
        pageFormat: page,
        margin: pw.EdgeInsets.symmetric(horizontal: marginX, vertical: marginY),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var r = 0; r * format.columns < chunk.length; r++)
              pw.Row(children: [for (final l in chunk.skip(r * format.columns).take(format.columns)) _shelfLabel(format, l, w, h)]),
          ],
        ),
      ),
    );
  }
  return document.save();
}

/// One label of a sheet, [w] by [h] points, in its hairline frame (the cut line).
pw.Widget _shelfLabel(LabelFormat format, PrintedLabel l, double w, double h) {
  final small = _isSmall(format);
  return pw.Container(
    width: w,
    height: h,
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.5)),
    padding: const pw.EdgeInsets.all(5),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        if (format.prints(LabelField.name))
          PdfText(
            l.name,
            maxLines: 2,
            overflow: pw.TextOverflow.clip,
            style: pw.TextStyle(fontSize: small ? 9 : 11, fontWeight: pw.FontWeight.bold),
          ),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            if (format.prints(LabelField.unitPrice) && l.unitPrice.isNotEmpty)
              PdfText(l.unitPrice, style: pw.TextStyle(fontSize: small ? 7 : 8))
            else
              pw.SizedBox(),
            if (format.prints(LabelField.price) && l.price.isNotEmpty)
              PdfText(
                l.price,
                style: pw.TextStyle(fontSize: small ? 14 : 18, fontWeight: pw.FontWeight.bold),
              ),
          ],
        ),
        if (l.text.isNotEmpty) PdfText(_wrapped(l.text), style: pw.TextStyle(fontSize: small ? 8 : 9)),
        if (format.prints(LabelField.barcode) && l.barcode != null)
          pw.BarcodeWidget(
            barcode: l.barcode!.symbology == LabelSymbology.ean13 ? pw.Barcode.ean13() : pw.Barcode.code128(),
            data: l.barcode!.data,
            width: _barcodeWidthOf(format, w),
            height: (small ? 8 : 10) * PdfPageFormat.mm,
            textStyle: const pw.TextStyle(fontSize: 6),
          ),
      ],
    ),
  );
}

/// The number of A4 pages [count] labels take in [format].
int shelfPagesOf(LabelFormat format, int count) => count <= 0 ? 1 : (count + format.perPage - 1) ~/ format.perPage;

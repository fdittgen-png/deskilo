// The page drawn on a Flutter canvas from the picture of its PDF, beside the PDF itself.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart' show resolveLayoutXmlFor;
import 'package:deskilo_document_pdf/deskilo_document_pdf.dart' show reportBlockWidgets;
import 'package:flutter/material.dart' hide Ink, InkImage;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquify/liquify.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'zz_proto/proto_design.dart';
import 'zz_proto/proto_pdf.dart';
import 'zz_proto/proto_picture.dart';
import 'zz_proto/proto_xml.dart';

// Where the pictures go.
final _out = Platform.environment['PROBE_OUT'] ?? '${Directory.systemTemp.path}/';
void report(String id, String what, Object? measured) => debugPrint('PROBE $id | $what | $measured');
ByteData _file(String path) => ByteData.sublistView(File(path).readAsBytesSync());

Object? _esc(Object? v) => switch (v) {
  final String s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;'),
  final List<dynamic> l => [for (final x in l) _esc(x)],
  final Map<dynamic, dynamic> m => {for (final e in m.entries) '${e.key}': _esc(e.value)},
  _ => v,
};

final _data = <String, Object?>{
  'workspace': 'Demo & Co', 'workspace_address': 'Street 1, 12345 Town', 'seller_legal_form': 'SARL', 'number': 'INV-2026-0042', 'member': 'A', 'client_name': 'Customer <A>',
  'client_address': 'Company Ltd\nStreet 2\n54321 Town', 'issued': '1 January 2026', 'due_date': '31 January 2026', 'period': 'January 2026', 'total': '1.234,56 €', 'net_total': '1.028,80 €',
  'vat_total': '205,76 €', 'payments': '0,00 €', 'has_vat': true, 'iban': 'XX00 0000 0000 0000 0000 0000 000', 'bic': 'SAMPLEXXXXX', 'payment_terms': 'Payable within 30 days. AVATAR To Ty Wa.',
  'late_penalty': 'Late payment: three times the legal rate.', 'special_mentions': 'A sample.', 'status_members': const <Object?>[],
  'lines': [for (var i = 0; i < 4; i++) {'label': 'Office Tower $i, monthly', 'qty': '1', 'unit_price': '257,20 €', 'amount': '308,64 €'}],
  'vat': [{'rate': '20 %', 'net': '1.028,80 €', 'amount': '205,76 €'}],
};

Future<pw.Document> _build(String template, {bool exact = true, String watermark = ''}) {
  exactText = exact;
  final filled = Template.parse(template, data: {...InvoicePdfTemplate.placeholderDefaults, for (final e in _data.entries) e.key: _esc(e.value)}).render();
  return buildLayoutDocument(document: parseLayoutXml(filled), recipientName: '${_data['client_name']}', recipientAddress: '${_data['client_address']}',
    documentTitle: 't', pageLabel: 'Page', baseFont: pw.Font.ttf(_file('assets/fonts/Roboto-Regular.ttf')), boldFont: pw.Font.ttf(_file('assets/fonts/Roboto-Bold.ttf')),
    watermark: watermark, markup: (source, images) => reportBlockWidgets(parseReportMarkup(source), images: images));
}

Color _color(PdfColor c, [double alpha = 1]) => Color.from(alpha: alpha, red: c.red, green: c.green, blue: c.blue);
TextPainter _text(InkText t) => TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: t.text, style: TextStyle(
  fontFamily: 'ReportRoboto', fontSize: t.size, fontWeight: t.font.contains('Bold') ? FontWeight.bold : FontWeight.normal, letterSpacing: t.spacing, color: _color(t.color, t.alpha),
  fontFeatures: const [ui.FontFeature.disable('kern'), ui.FontFeature.disable('liga')])))..layout();

/// The painter a designer's page would use: it knows nothing of layout, it repeats what the PDF draws.
class PagePainter extends CustomPainter {
  PagePainter(this.picture, this.height);
  final List<Ink> picture;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    for (final ink in picture) {
      switch (ink) {
        case InkText():
          final t = _text(ink), o = ink.origin;
          canvas..save()..translate(o.x, height - o.y)..rotate(-angleOf(ink.at));
          t.paint(canvas, Offset(0, -t.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
          canvas.restore();
        case InkRect(:final rect, :final fill, :final at):
          final p = at.transformed3(at.getTranslation()..setValues(rect.left, rect.bottom, 0));
          if (fill != null) canvas.drawRect(Rect.fromLTWH(p.x, height - p.y - rect.height, rect.width, rect.height), Paint()..color = _color(fill));
        case InkImage(): break;
      }
    }
  }

  @override
  bool shouldRepaint(PagePainter old) => old.picture != picture;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('ReportRoboto')..addFont(Future.value(_file('assets/fonts/Roboto-Regular.ttf')))..addFont(Future.value(_file('assets/fonts/Roboto-Bold.ttf')));
    await loader.load();
  });

  test('S1 every word is as wide on the screen as in the PDF', () async {
    final doc = await _build(compileDesign(readDesign(defaultLetterLayoutXml('invoice', const LetterStrings()))), watermark: 'COPY');
    final page = doc.document.pdfPageList.pages.first;
    var worst = 0.0, count = 0;
    String? word;
    for (final t in pagePictures(doc.document).first.whereType<InkText>()) {
      final font = page.fonts.values.whereType<PdfTtfFont>().firstWhere((f) => f.fontName == t.font);
      final paper = font.stringMetrics(t.text, letterSpacing: t.spacing / t.size).advanceWidth * t.size;
      final off = (_text(t).width - paper).abs();
      count++;
      if (off > worst) { worst = off; word = t.text; }
    }
    report('S1', '$count words: the largest difference in width', '${(worst * 25.4 / 72).toStringAsFixed(3)} mm ("$word")');
  });

  testWidgets('S2 the page as a picture', (tester) async {
    tester.view.physicalSize = const Size(1190.55, 1683.78);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    late pw.Document doc;
    late Uint8List pdf;
    await tester.runAsync(() async {
      doc = await _build(compileDesign(readDesign(defaultLetterLayoutXml('invoice', const LetterStrings()))));
      pdf = await doc.save();
    });
    File('${_out}page.pdf').writeAsBytesSync(pdf);
    final key = GlobalKey();
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: RepaintBoundary(key: key, child: ColoredBox(color: Colors.white, child: CustomPaint(
      size: const Size(595.27559, 841.88976), painter: PagePainter(pagePictures(doc.document).first, 841.88976))))));
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('${_out}page_screen.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
    report('S2', 'written', 'page.pdf (${pdf.length} bytes), page_screen.png');
  });

  test('S3 the layouts the app itself resolves (bodies as <markup>) survive reading and writing', () async {
    final broken = <String>[];
    final kinds = ['invoice', 'proforma', 'statement', 'agreement', 'payments', 'usage', 'status', 'purchase_order', 'quote', 'order', 'delivery_note', 'r1'];
    for (final kind in kinds) {
      final xml = resolveLayoutXmlFor(template: InvoicePdfTemplate.empty, kindId: kind, letterStandard: true)!;
      final written = writeDesign(readDesign(xml));
      List<String> words(pw.Document d) => [for (final (i, p) in pagePictures(d.document).indexed) for (final t in p.whereType<InkText>()) '$i ${inkAt(d.document.pdfPageList.pages[i], t)}'];
      final a = words(await _build(xml, exact: false)), b = words(await _build(compileDesign(readDesign(written))));
      if (a.join('\n') != b.join('\n')) {
        final i = math.min(a.length, b.length) == 0 ? 0 : [for (var i = 0; i < math.min(a.length, b.length); i++) i].firstWhere((i) => a[i] != b[i], orElse: () => 0);
        broken.add('$kind ${a.length}/${b.length}: ${a.skip(i).take(2).toList()} against ${b.skip(i).take(2).toList()}');
      }
    }
    report('S3', '${kinds.length} layouts of the app print the same after version 1 -> 2', broken.isEmpty ? 'yes' : broken);
  });

  test('S4 the time in Flutter\'s own engine', () async {
    final template = compileDesign(readDesign(defaultLetterLayoutXml('invoice', const LetterStrings())));
    final regular = pw.Font.ttf(_file('assets/fonts/Roboto-Regular.ttf')), bold = pw.Font.ttf(_file('assets/fonts/Roboto-Bold.ttf'));
    final sums = List.filled(4, 0.0);
    Future<void> once(bool count) async {
      final w = Stopwatch()..start();
      double lap() { final t = w.elapsedMicroseconds / 1000; w.reset(); return t; }
      exactText = true;
      final filled = Template.parse(template, data: {...InvoicePdfTemplate.placeholderDefaults, for (final e in _data.entries) e.key: _esc(e.value)}).render();
      final a = lap();
      final document = parseLayoutXml(filled);
      final b = lap();
      final doc = await buildLayoutDocument(document: document, recipientName: 'C', recipientAddress: 'S', documentTitle: 't', pageLabel: 'Page', baseFont: regular, boldFont: bold);
      final c = lap();
      pagePictures(doc.document);
      final d = lap();
      if (count) for (final (i, t) in [a, b, c, d].indexed) { sums[i] += t / 20; }
    }
    for (var i = 0; i < 10; i++) { await once(false); }
    for (var i = 0; i < 20; i++) { await once(true); }
    report('S4', 'one page: fill, read, lay out, picture', '${[for (final s in sums) s.toStringAsFixed(1)]} ms');
  });
}

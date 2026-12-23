// PROTOTYPE CHECK: every shipped band design turned into elements, printed and compared with what it prints today.
//   dart --packages=.dart_tool/package_config.json bands_probe.dart <bands.json made by ui/zz_probe_export_test.dart>
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo_document_pdf/deskilo_document_pdf.dart' show reportBlockWidgets;
import 'package:deskilo_document_pdf/report_flow_page.dart';
import 'package:liquify/liquify.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'proto_bands.dart';
import 'proto_design.dart';
import 'proto_pdf.dart';
import 'proto_picture.dart';
import 'proto_xml.dart';

pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));
final base = _ttf('assets/fonts/Roboto-Regular.ttf'), bold = _ttf('assets/fonts/Roboto-Bold.ttf');

Object? _esc(Object? v) => switch (v) {
  final String s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;'),
  final List<dynamic> l => [for (final x in l) _esc(x)],
  final Map<dynamic, dynamic> m => {for (final e in m.entries) '${e.key}': _esc(e.value)},
  _ => v,
};

typedef Word = ({int page, String text, double x, double y});
List<Word> words(pw.Document d) => [
  for (final (i, picture) in pagePictures(d.document).indexed)
    for (final ink in picture.whereType<InkText>())
      (page: i, text: ink.text, x: mm(ink.origin.x), y: topMm(d.document.pdfPageList.pages[i], ink.origin.y)),
];

pw.Document bandDocument(RenderedReport r) => drawnPages('t', [
  reportFlowPage(
    pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4, theme: pw.ThemeData.withFont(base: base, bold: bold), margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44)),
    documentTitle: 't', pageLabel: 'Page',
    firstHeader: (_) => reportBlockWidgets(r.header),
    continuation: r.continuation.isEmpty ? null : (_) => reportBlockWidgets(r.continuation),
    footer: (_) => reportBlockWidgets(r.footer),
    body: (_) => reportBlockWidgets(r.body)),
]);

Future<void> main(List<String> args) async {
  final all = jsonDecode(File(args.first).readAsStringSync()) as Map<String, Object?>;
  // a value of several lines loses its style after the first in a band (E30); one line each here, so places can be compared
  Object? oneLine(Object? v) => switch (v) { final String s => s.replaceAll('\n', ', '), final List<dynamic> l => [for (final x in l) oneLine(x)], final Map<dynamic, dynamic> m => {for (final e in m.entries) '${e.key}': oneLine(e.value)}, _ => v };
  final sample = (oneLine(all['sample']) as Map).cast<String, Object?>();
  final lists = sample.entries.where((e) => e.value is List).toList();
  final long = {...sample, for (final e in lists) e.key: [for (var i = 0; i < 12; i++) ...(e.value! as List)]};
  final done = <String>{};
  var designs = 0, zones = 0, kept = 0, sameWords = 0, wordCount = 0, middle = 0, closer = 0, off = 0, elements = 0;
  final notes = <String>[];
  for (final d in (all['designs']! as List).cast<Map<String, Object?>>()) {
    String z(String n) => d[n]! as String;
    if (!done.add('${z('header')}~${z('continuation')}~${z('body')}~${z('footer')}')) continue;
    final name = '${d['kind']}/${d['preset']}';
    designs++;
    final design = readDesign(writeDesign(designFromBands(header: z('header'), continuation: z('continuation'), body: z('body'), footer: z('footer'))));
    for (final zone in design.children) {
      zones++;
      if (every(zone).any((n) => n.type == 'markup')) { kept++; notes.add('$name: the ${zone.type} stays <markup>'); }
      elements += every(zone).length - 1;
    }
    for (final data in [sample, long, {for (final e in sample.entries) e.key: e.value is List ? const <Object?>[] : e.value is String ? 'x' : e.value}]) {
      final report = renderReportBands(bands: ReportBands(header: z('header'), continuation: z('continuation'), body: z('body'), footer: z('footer')), data: data);
      if (report == null) { notes.add('$name: the bands do not print with these data'); continue; }
      final a = words(bandDocument(report));
      exactText = true;
      final filled = Template.parse(compileDesign(design), data: {...InvoicePdfTemplate.placeholderDefaults, 'status_members': const <Object?>[], 'document_title': 't', for (final e in data.entries) e.key: _esc(e.value)}).render();
      final b = words(await buildLayoutDocument(document: parseLayoutXml(filled), documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold,
        markup: (source, images) => reportBlockWidgets(parseReportMarkup(source), images: images)));
      wordCount += a.length;
      final ta = a.map((w) => w.text).join(' '), tb = b.map((w) => w.text).join(' ');
      if (ta != tb) {
        final i = [for (var i = 0; i < a.length; i++) i].firstWhere((i) => i >= b.length || a[i].text != b[i].text, orElse: () => a.length);
        notes.add(a.isEmpty ? '$name: nothing is printed today, the body is empty (E46)' : '$name: another order from the ${i + 1}th of ${a.length}/${b.length} words, at the end of a page');
        continue;
      }
      sameWords++;
      for (final (i, w) in a.indexed) {
        final o = b[i];
        if ((w.x - o.x).abs() > 0.15) middle++;
        if (w.page != o.page) continue; // a tighter page moves the break
        final up = w.y - o.y, steps = up / (8 * 25.4 / 72);
        if (up.abs() > 0.05) { steps > 0 && (steps - steps.roundToDouble()).abs() < 0.03 ? closer++ : off++; }
      }
    }
  }
  print('$designs different designs, $zones zones, $elements elements; $kept zones keep <markup>');
  print('$sameWords prints of ${designs * 3} with the same words in the same order, $wordCount words');
  print('$middle words stand at another x (middle cells, now in line), $closer closer by whole gaps of 8 pt, $off at another height');
  notes.toSet().forEach(print);
}

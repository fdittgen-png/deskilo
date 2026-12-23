// The repair of endless and refused documents, shown on the PDF library alone (asserts off, as in the shipped app).
//   dart compile exe --packages=.dart_tool/package_config.json endless_fix_probe.dart -o fix.exe && fix.exe
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));
final theme = pw.ThemeData.withFont(base: _ttf('assets/fonts/Roboto-Regular.ttf'), bold: _ttf('assets/fonts/Roboto-Bold.ttf'));

class TooTall implements Exception {
  TooTall(this.pages);
  final int pages;
  @override
  String toString() => 'refused after $pages pages without an end';
}

Future<String> run(List<pw.Widget> body, {int? most}) async {
  final watch = Stopwatch()..start();
  try {
    final doc = pw.Document()
      ..addPage(pw.MultiPage(
        pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20 * PdfPageFormat.mm), theme: theme),
        header: most == null ? null : (c) => c.pageNumber > most ? throw TooTall(most) : pw.SizedBox(),
        build: (_) => body));
    final bytes = await doc.save();
    return 'printed on ${RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(latin1.decode(bytes)).length} pages, ${watch.elapsedMilliseconds} ms';
  } on Object catch (e) {
    return '${e.toString().split('\n').first.substring(0, e.toString().split('\n').first.length.clamp(0, 90))} (${watch.elapsedMilliseconds} ms)';
  }
}

pw.Widget columns(List<List<pw.Widget>> cols) => pw.Partitions(children: [
  for (final (i, c) in cols.indexed)
    pw.Partition(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      for (final w in c) pw.Padding(padding: pw.EdgeInsets.only(left: i == 0 ? 0 : 16), child: w),
    ])),
]);

/// The columns of today: each has the same width, all after the first with 16 of padding at their left.
pw.Widget rowOf(List<List<pw.Widget>> cols) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
  for (final (i, c) in cols.indexed)
    pw.Expanded(child: pw.Padding(padding: pw.EdgeInsets.only(left: i == 0 ? 0 : 16), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: c))),
]);
Future<List<String>> places(List<pw.Widget> body) async {
  final doc = pw.Document()..addPage(pw.MultiPage(
    pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20 * PdfPageFormat.mm), theme: theme), build: (_) => body));
  return [for (final i in textPositions(await doc.save())) '${i.page}:${i.xMm.toStringAsFixed(2)},${i.yMm.toStringAsFixed(2)}'];
}

Future<void> main() async {
  final lines = [for (var i = 0; i < 80; i++) pw.Text('line $i')];
  final long = 'word ' * 6000;
  print('F3 a text of 6,000 words straight on the page, as today: ${await run([pw.Text(long)])}');
  print('F3 the same with overflow: span: ${await run([pw.Text(long, overflow: pw.TextOverflow.span)])}');
  print('F4 columns inside a column, with a limit on the pages: ${await run([pw.Column(children: [pw.Row(children: [pw.Column(children: lines)])])], most: 120)}');
  print('F4 one row taller than a page, with the same limit: ${await run([pw.Table(children: [pw.TableRow(children: [pw.Text(long)])])], most: 120)}');
  print('F5 the columns given straight to the page as Partitions: ${await run([pw.Text('before'), columns([lines, [pw.Text('right')]]), pw.Text('after')])}');
  print('F6 a table of 2,000 rows under the same rule (20 + rows): ${await run([pw.Table(children: [for (var i = 0; i < 2000; i++) pw.TableRow(children: [pw.Text('row $i')])])], most: 2020)}');
  List<List<pw.Widget>> three() => [
    [pw.Text('one'), pw.Text('a longer text that has to break its line inside a third of the page')],
    [pw.Text('two')],
    [pw.Table(columnWidths: const {0: pw.FlexColumnWidth(60), 1: pw.FlexColumnWidth(40)}, children: [pw.TableRow(children: [pw.Text('three'), pw.Text('3', textAlign: pw.TextAlign.right)])])],
  ];
  final a = await places([pw.Text('before'), rowOf(three()), pw.Text('after')]), b = await places([pw.Text('before'), columns(three()), pw.Text('after')]);
  print('F7 three short columns as partitions stand where they stand today: ${a.join(' ') == b.join(' ')}, ${a.length} words${a.join(' ') == b.join(' ') ? '' : ' ($a / $b)'}');
  final right = await places([pw.Text('right', textAlign: pw.TextAlign.right)]);
  final rightInColumn = await places([pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [pw.Text('right', textAlign: pw.TextAlign.right)])]);
  final rightSpan = await places([pw.Text('right', textAlign: pw.TextAlign.right, overflow: pw.TextOverflow.span)]);
  print('F8 a text aligned right: straight on the page $right, inside a stretched column $rightInColumn, straight on the page with span $rightSpan');
}

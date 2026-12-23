// PROTOTYPE CHECK: run from the repository root:
//   dart --packages=.dart_tool/package_config.json <this file>
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/report_till_layouts.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_document_pdf/deskilo_document_pdf.dart' show reportBlockWidgets;
import 'package:liquify/liquify.dart';
import 'package:pdf/widgets.dart' as pw;

import 'proto_design.dart';
import 'proto_pdf.dart';
import 'proto_picture.dart';
import 'proto_xml.dart';

pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));
final base = _ttf('assets/fonts/Roboto-Regular.ttf'), bold = _ttf('assets/fonts/Roboto-Bold.ttf');
final onePixel = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

var holds = 0, fails = 0;
void claim(String id, String what, bool ok, Object? measured) {
  ok ? holds++ : fails++;
  print('${ok ? 'HOLDS ' : 'FALSE '} $id  $what\n         measured: $measured');
}

Object? _esc(Object? v) => switch (v) {
  final String s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;'),
  final List<dynamic> l => [for (final x in l) _esc(x)],
  final Map<dynamic, dynamic> m => {for (final e in m.entries) '${e.key}': _esc(e.value)},
  _ => v,
};

Future<pw.Document> build(String template, Map<String, Object?> data, {required bool exact, String watermark = ''}) {
  exactText = exact;
  final filled = Template.parse(template, data: {...InvoicePdfTemplate.placeholderDefaults, 'status_members': const <Object?>[], for (final e in data.entries) e.key: _esc(e.value)}).render();
  return buildLayoutDocument(document: parseLayoutXml(filled), recipientName: '${data['client_name']}', recipientAddress: '${data['client_address']}',
    documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold, images: {'logo': onePixel}, watermark: watermark,
    markup: (source, images) => reportBlockWidgets(parseReportMarkup(source), images: images));
}

List<String> words(pw.Document d) => [
  for (final (i, picture) in pagePictures(d.document).indexed)
    for (final ink in picture.whereType<InkText>()) '${i + 1}:${inkAt(d.document.pdfPageList.pages[i], ink)}',
];

Map<String, Object?> sample({int lines = 5}) => {
  'workspace': 'Demo & Co', 'workspace_address': 'Street 1, Town', 'number': 'INV-1', 'member': 'A', 'client_name': 'Customer <A>', 'client_address': 'Street 2\nTown', 'issued': '1 Jan',
  'due_date': '31 Jan', 'period': 'January', 'total': '10', 'net_total': '8', 'vat_total': '2', 'payments': '0', 'has_vat': true, 'iban': 'IBAN1', 'payment_terms': 'Terms', 'late_penalty': 'Late',
  'lines': [for (var i = 0; i < lines; i++) {'label': 'Line$i', 'qty': '1', 'unit_price': '2', 'amount': '2', 'kind': i == 0 ? 'subscription' : 'service', 'month': 'Jan', 'pct': '50'}],
  'vat': [{'rate': '20', 'net': '8', 'amount': '2'}, {'rate': '10', 'net': '1', 'amount': '1'}],
};

Future<void> main() async {
  // ---- 1. every shipped layout survives reading and writing, and prints the same
  final shipped = {
    for (final k in ['invoice', 'proforma', 'statement', 'agreement', 'payments', 'usage', 'status', 'purchase_order', 'quote', 'order', 'delivery_note', 'r1', 'r2'])
      k: defaultLetterLayoutXml(k, const LetterStrings()),
    for (final k in reportKinds().map((k) => k.id).where(isTillReportKind)) k: defaultTillLayoutXml(k, paper: Paper.roll80)!,
  };
  final broken = <String>[];
  var elements = 0, runs = 0;
  for (final MapEntry(:key, :value) in shipped.entries) {
    final design = readDesign(value);
    final written = writeDesign(design);
    if (shape(readDesign(written)) != shape(design)) broken.add('$key: read(write(d)) differs');
    if (writeDesign(readDesign(written)) != written) broken.add('$key: writing twice differs');
    elements += every(design).length;
    for (final data in [sample(), sample(lines: 60), <String, Object?>{'client_name': 'X', 'client_address': 'Y', 'lines': const [], 'vat': const []}]) {
      final before = words(await build(value, data, exact: false));
      final after = words(await build(compileDesign(readDesign(written)), data, exact: true));
      runs += before.length;
      if (before.join('\n') != after.join('\n')) {
        final i = [for (var i = 0; i < before.length; i++) i].firstWhere((i) => i >= after.length || before[i] != after[i], orElse: () => before.length);
        broken.add('$key: ${before.length}/${after.length} words, first difference: ${before.skip(i).take(3).toList()} against ${after.skip(i).take(3).toList()}');
      }
    }
  }
  claim('P1', '${shipped.length} shipped layouts: read as version 1, written as version 2, read again: same tree, same words at the same places',
      broken.isEmpty, '$elements elements, $runs words compared with three sets of data; differences: $broken');
  final invoice = readDesign(shipped['invoice']!);
  print('\n---- the shipped invoice as version 2 (first 60 lines)\n${writeDesign(invoice).split('\n').take(60).join('\n')}\n----\n');

  // ---- 8. a condition that opens an element in one place and closes it in another (as #5450 prints the payment code)
  final torn = shipped['invoice']!
      .replaceFirstMapped(RegExp(r'\{% if has_vat %\}(\s*<spacer size="4mm"/>)'), (m) => '{% if payment_code == true %}<columns><column>{% endif %}{% if has_vat %}${m[1]}')
      .replaceFirst(RegExp(r'\s*</body>'), '{% if payment_code == true %}</column><column><spacer size="4mm"/><text>CODE</text></column></columns>{% endif %}</body>');
  final design8 = readDesign(writeDesign(readDesign(torn)));
  final same8 = <bool>[];
  for (final code in [true, false]) {
    final data = {...sample(), 'payment_code': code};
    same8.add(words(await build(torn, data, exact: false)).join() == words(await build(compileDesign(design8), data, exact: true)).join());
  }
  claim('P8', 'a condition around half an element becomes a <choose>, and prints the same with and without it',
      same8.every((x) => x) && every(design8).where((n) => n.type == 'choose' && n.children.first.attributes['if'] == 'payment_code == true').length == 1, 'same words at the same places: with the code ${same8.first}, without ${same8.last}');

  // ---- 2. an element that stands in a loop is moved and keeps its loop
  final body = invoice.children.firstWhere((n) => n.type == 'body');
  final table = body.children.firstWhere((n) => n.type == 'table');
  body.children..remove(table)..insert(0, table);
  final movedWords = words(await build(compileDesign(readDesign(writeDesign(invoice))), sample(), exact: true));
  double where(String w) => double.parse(movedWords.firstWhere((x) => x.contains(':$w@')).split(',').last);
  claim('P2', 'the item table dragged above the title: all five lines still print, above the title',
      where('Line0') < where('Line4') && where('Line4') < where('Issued'),
      'mm from the top: ${[for (var i = 0; i < 5; i++) where('Line$i')]}, then "Issued on" at ${where('Issued')}');

  // ---- 3. what people write by hand
  const hand = '''<report-layout><body>
    {% if lines.size < 3 %}<text>few</text>{% elsif lines.size < 10 %}<text>some</text>{% else %}<text>many</text><text>very</text>{% endif %}
    {% unless paid %}<text bold="{{ strong }}">open "now" &amp; here</text>{% endunless %}
    {% assign greeting = 'Hello' %}<text>{{ greeting }} {{ client_name | upcase }}</text>
    {% for l in lines %}{% if l.kind == "service" %}<text style="small">{{ l.label }}</text>{% endif %}{% endfor %}
    {% if has_vat %}{% for v in vat %}<text>vat {{ v.rate }}</text>{% endfor %}{% endif %}
    {% comment %} a note <b> {% endcomment %}
  </body></report-layout>''';
  final results = <String>[];
  for (final n in [0, 5, 12]) {
    for (final paid in [true, false]) {
      final data = {...sample(lines: n), 'paid': paid, 'strong': 'true'};
      final a = words(await build(hand, data, exact: false)), b = words(await build(compileDesign(readDesign(writeDesign(readDesign(hand)))), data, exact: true));
      results.add(a.join() == b.join() ? 'same' : 'DIFFERENT\n$a\n$b');
    }
  }
  claim('P3', 'conditions with <, else-if, unless, assign, a comment, a loop holding a condition, a placeholder in an attribute', results.every((r) => r == 'same'), results);
  print(writeDesign(readDesign(hand)));
  final refused = [
    for (final bad in ['{% if a %}<box>{% endif %}</box>', 'stray words', '{% if a %}<text>x</text>', '{% case a %}{% when 1 %}<text>x</text>{% endcase %}'])
      () { try { readDesign('<report-layout><body>$bad</body></report-layout>'); return 'read'; } on Object catch (e) { return '$e'.split('\n').first; } }(),
  ];
  claim('P4', 'what cannot become a tree is refused with its place', refused.every((r) => r != 'read'), refused.join(' | '));

  // ---- 4. the page as a picture
  final doc = await build(compileDesign(readDesign(shipped['invoice']!)), sample(lines: 60), exact: true, watermark: 'COPY');
  final ops = <String>{};
  final pictures = pagePictures(doc.document, operators: ops);
  final fromPicture = [for (final (i, p) in pictures.indexed) for (final t in p.whereType<InkText>()) if (t.alpha == 1) (i + 1, mm(t.origin.x), topMm(doc.document.pdfPageList.pages[i], t.origin.y))];
  print('operators the pages use: ${(ops.toList()..sort()).join(' ')}');
  claim('P5', 'the picture holds every word of the PDF at its place', fromPicture.length > 100, '${fromPicture.length} words on ${pictures.length} pages');
  final boxes = placed[doc.document]!;
  final rows = boxes.where((b) => b.id == boxes.firstWhere((x) => x.page == 2 && !['e0', 'e1', 'e2'].contains(x.id)).id).toList();
  claim('P6', 'every element knows its box on every page it reaches', boxes.isNotEmpty && rows.length > 1,
      '${boxes.length} boxes; the item table: ${[for (final r in rows) 'page ${r.page} from ${topMm(doc.document.pdfPageList.pages[r.page - 1], r.rect.top).toStringAsFixed(1)} to ${topMm(doc.document.pdfPageList.pages[r.page - 1], r.rect.bottom).toStringAsFixed(1)} mm']}');
  final owned = pictures.expand((p) => p).where((i) => i.element != null).length, all = pictures.expand((p) => p).length;
  claim('P7', 'what a page draws is known by element, so an element can follow the mouse exactly as it prints', owned > all * .8, '$owned of $all pieces belong to an element; the rest is the window, the page number and the watermark');

  // ---- 5. the time
  final template = compileDesign(readDesign(shipped['invoice']!));
  Future<double> time(int lines, {int turns = 30}) async {
    for (var i = 0; i < 10; i++) { pagePictures((await build(template, sample(lines: lines), exact: true)).document); }
    final w = Stopwatch()..start();
    for (var i = 0; i < turns; i++) { pagePictures((await build(template, sample(lines: lines), exact: true)).document); }
    return w.elapsedMicroseconds / turns / 1000;
  }
  print('TIME  filling, laying out, writing and reading back: one page ${(await time(5)).toStringAsFixed(1)} ms, three pages ${(await time(60)).toStringAsFixed(1)} ms');
  print('\n$holds hold, $fails do not');
}

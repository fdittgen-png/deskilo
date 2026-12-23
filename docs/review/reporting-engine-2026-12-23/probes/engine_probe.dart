// Pure Dart probe of the report engine and its file format. Run from the
// repository root:
//   dart --packages=.dart_tool/package_config.json <this file>
// Each line says what was claimed, what was measured and whether it holds.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf.dart' show buildBandedLetterPdf;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/report_placeholder.dart';
import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/layout_xml.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));
final base = _ttf('assets/fonts/Roboto-Regular.ttf');
final bold = _ttf('assets/fonts/Roboto-Bold.ttf');

final onePixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

var holds = 0, fails = 0;
void claim(String id, String what, bool ok, Object? measured) {
  ok ? holds++ : fails++;
  print('${ok ? 'HOLDS ' : 'FALSE '} $id  $what\n         measured: $measured');
}

Future<List<InkAt>> ink(String xml, Map<String, Object?> data, {Map<String, Uint8List> images = const {}, String watermark = ''}) async {
  final bytes = await buildLayoutPdf(
    document: renderLayoutDocument(xml, data),
    data: data, documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold, images: images, watermark: watermark);
  return textPositions(bytes);
}

Object? thrown(void Function() f) {
  try { f(); return null; } on Object catch (e) { return e; }
}

Future<Object?> thrownAsync(Future<void> Function() f) async {
  try { await f(); return null; } on Object catch (e) { return e; }
}

int count(String s, String what) => RegExp(RegExp.escape(what)).allMatches(s).length;

String layout(String inner, {String attrs = 'margin="20mm"'}) => '<report-layout $attrs>$inner</report-layout>';

Future<void> main() async {
  final kind = reportKindById('invoice')!;

  // ---- the exchange file
  final shipped = defaultLetterLayoutXml('invoice', const LetterStrings());
  final file = buildReportLayoutFile(kind: kind, language: '', workspaceName: 'W', layoutXml: shipped, exportedAt: DateTime.utc(2026, 12, 23));
  final back = parseReportLayoutFile(file, expectedKind: kind);
  final body = back.layoutXml; // without the help text the file carries as a comment
  claim('E1', 'export of the shipped invoice layout loses every loop, and every condition around an element',
      count(shipped, '{% for') > 0 && count(body, '{% for') == 0,
      'for: ${count(shipped, '{% for')} -> ${count(body, '{% for')}; if: ${count(shipped, '{% if')} -> ${count(body, '{% if')} '
      '(what is left sits inside a text or cell)');
  final data = <String, Object?>{
    'workspace': 'Demo', 'number': 'INV-1', 'client_name': 'Customer A', 'client_address': 'Street 1\nTown', 'total': '10',
    'lines': [for (var i = 0; i < 5; i++) {'label': 'Line $i', 'qty': '1', 'unit_price': '2', 'amount': '2'}],
  };
  LayoutTable firstTable(LayoutDocument d) => d.body.children.whereType<LayoutTable>().first;
  final before = renderLayoutDocument(shipped, data), after = renderLayoutDocument(back.layoutXml, data);
  claim('E2', 'the same invoice printed after export + import has one item row instead of five',
      firstTable(before).rows.length == 6 && firstTable(after).rows.length == 2,
      'rows incl. heading ${firstTable(before).rows.length} -> ${firstTable(after).rows.length}; its label cell: "${firstTable(after).rows.last.cells.first.text}"');
  String all(LayoutDocument d) => layoutToXml(d);
  claim('E3', 'after export + import both branches of an if print',
      count(all(before), 'Remaining to pay') == 0 && count(all(after), 'Remaining to pay') == 1 && count(all(after), 'Balance due') == 1,
      'before: ${count(all(before), 'Remaining to pay')} "Remaining to pay", ${count(all(before), 'Balance due')} "Balance due"; '
      'after: ${count(all(after), 'Remaining to pay')} and ${count(all(after), 'Balance due')}');
  claim('E4', 'a condition with < makes the export throw',
      thrown(() => buildReportLayoutFile(kind: kind, language: '', workspaceName: 'W',
          layoutXml: layout('<body>{% if lines.size < 3 %}<text>few</text>{% endif %}</body>'), exportedAt: DateTime.utc(2026))) != null,
      thrown(() => buildReportLayoutFile(kind: kind, language: '', workspaceName: 'W',
          layoutXml: layout('<body>{% if lines.size < 3 %}<text>few</text>{% endif %}</body>'), exportedAt: DateTime.utc(2026))));
  claim('E5', 'the same condition prints',
      thrown(() => renderLayoutDocument(layout('<body>{% if lines.size < 3 %}<text>few</text>{% endif %}</body>'), {'lines': []})) == null,
      renderLayoutDocument(layout('<body>{% if lines.size < 3 %}<text>few</text>{% endif %}</body>'), {'lines': []}).body.children.length);
  claim('E6', 'a placeholder in an attribute prints but cannot be imported or exported',
      thrown(() => renderLayoutDocument(layout('<body><text bold="{{ b }}">x</text></body>'), {'b': 'true'})) == null &&
      thrown(() => buildReportLayoutFile(kind: kind, language: '', workspaceName: 'W', layoutXml: layout('<body><text bold="{{ b }}">x</text></body>'), exportedAt: DateTime.utc(2026))) != null,
      thrown(() => buildReportLayoutFile(kind: kind, language: '', workspaceName: 'W', layoutXml: layout('<body><text bold="{{ b }}">x</text></body>'), exportedAt: DateTime.utc(2026))));

  // ---- the codec
  const markup = '# Title\n\nFirst paragraph\n\n:::\nleft\n|||\nright\n:::\n\nSecond paragraph';
  final m = (parseLayoutXml(layout('<body><markup>$markup</markup></body>')).body.children.single as LayoutMarkup).source;
  claim('E7', 'blank lines of <markup> are dropped, so its spacing is lost',
      parseReportMarkup(markup).whereType<ReportSpacer>().length == 3 && parseReportMarkup(m).whereType<ReportSpacer>().isEmpty,
      'spacers in the band ${parseReportMarkup(markup).whereType<ReportSpacer>().length}, in <markup> ${parseReportMarkup(m).whereType<ReportSpacer>().length}');
  final once = parseLayoutXml(layout('<body><markup>$markup</markup><text>line one\nline two</text></body>'));
  final twice = parseLayoutXml(layoutToXml(once));
  claim('E8', 'writing a layout merges the lines of <markup> into one',
      (twice.body.children.first as LayoutMarkup).source != (once.body.children.first as LayoutMarkup).source,
      jsonEncode([(once.body.children.first as LayoutMarkup).source, (twice.body.children.first as LayoutMarkup).source]));
  claim('E9', 'writing a layout merges the lines of a two-line <text>',
      (twice.body.children.last as LayoutText).text != (once.body.children.last as LayoutText).text,
      jsonEncode([(once.body.children.last as LayoutText).text, (twice.body.children.last as LayoutText).text]));
  final tiny = const Length(0.0000001, LengthUnit.mm).toString();
  claim('E10', 'a very small length is written in a spelling the reader refuses',
      thrown(() => Length.parse(tiny)) != null, '"$tiny" -> ${thrown(() => Length.parse(tiny))}');
  final long = const Length(10 / 3, LengthUnit.mm).toString();
  claim('E11', 'a dragged length is written with every digit', long.length > 8, long);
  claim('E12', 'an unknown attribute is ignored in silence', thrown(() => parseLayoutXml(layout('<body><text colour="red" wdith="4mm">x</text></body>'))) == null, 'no error');
  claim('E13', 'text directly in a zone is ignored in silence', parseLayoutXml(layout('<body>Hello<text>x</text></body>')).body.children.length == 1, 'no error, "Hello" gone');
  claim('E14', 'a second <body> replaces the first in silence',
      ((parseLayoutXml(layout('<body><text>one</text></body><body><text>two</text></body>')).body.children.single) as LayoutText).text == 'two', 'only "two" is left');

  // ---- the page
  final logo = {'logo': Uint8List.fromList(onePixel)};
  final small = await ink(layout('<header height="25mm"><image name="logo" h="12mm"/><text style="heading">Business</text></header><recipient window="fr"/><body y="90mm"><text>b</text></body>'), data, images: logo);
  final tall = await ink(layout('<header height="25mm"><image name="logo" h="26mm"/><text style="heading">Business</text></header><recipient window="fr"/><body y="90mm"><text>b</text></body>'), data, images: logo);
  bool top(InkAt i) => i.page == 1 && i.yMm < 45;
  claim('E15', 'a first picture 1 mm too tall removes the whole letterhead, the name too',
      small.any(top) && !tall.any(top), 'text above 45 mm: ${small.where(top).length} with a 12 mm logo, ${tall.where(top).length} with a 26 mm logo');
  final over = await ink(layout('<body><text x="0" y="0">one\ntwo\nthree</text><text>after</text></body>'), const {});
  final ys = over.map((i) => i.yMm).toList()..sort();
  claim('E16', 'a placed text of three lines is counted as one: the next element prints over it',
      over.length == 4 && ys[3] - ys[0] < 12, 'baselines in mm: ${ys.map((y) => y.toStringAsFixed(1)).join(', ')}');
  final order = await ink(layout('<body><text>first in the file</text><text x="0" y="0">placed</text></body>'), const {});
  claim('E17', 'a placed element pushes the flowing ones down, whatever their order in the file',
      order.length > 1, order.map((i) => i.yMm.toStringAsFixed(1)).join(', '));
  final longColumn = List.generate(80, (i) => '<text>line $i</text>').join();
  final columnError = await thrownAsync(() => ink(layout('<body><columns><column>$longColumn</column><column><text>r</text></column></columns></body>'), const {}));
  claim('E18', 'columns longer than a page make the document fail', columnError != null, columnError.toString().split('\n').first);
  Future<Object?> failure(String inner) => thrownAsync(() => ink(layout('<body>$inner</body>'), const {}, images: logo));
  String first(Object? e) => e == null ? 'printed' : e.toString().split('\n').first;
  final longRows = List.generate(80, (i) => '<row><cell>line $i</cell></row>').join();
  final flows = [
    for (final inner in ['<box>$longColumn</box>', '<box w="100%">$longColumn</box>', '<table><col/>$longRows</table>', '<table w="100%"><col/>$longRows</table>', '<image name="logo" h="280mm"/>'])
      first(await failure(inner)),
  ];
  claim('E19', 'a long box, a long table and a tall picture do print', flows.every((f) => f == 'printed'), flows.join(' / '));
  final tallSpace = await failure('<spacer size="280mm"/>');
  claim('E20', 'a space taller than the page makes the document fail', tallSpace != null, first(tallSpace));
  final flat = await ink(layout('<body>$longColumn</body>'), const {});
  claim('E21', 'the same lines directly in the body flow over pages', flat.map((i) => i.page).toSet().length > 1, 'pages: ${flat.map((i) => i.page).toSet().length}');
  final numbered = await ink(layout('<body><text>x</text></body>'), const {});
  claim('E22', 'a layout of one page carries no page number, whatever the document asks', numbered.length == 1, 'texts on the page: ${numbered.length}');
  final half = await ink(layout('<body><columns><column><text>l</text></column><column><table><col w="50%"/><col w="50%"/><row><cell>a</cell><cell>b</cell></row></table><text x="50%" y="0">p</text></column></columns></body>'), const {});
  final xs = half.map((i) => i.xMm).toList()..sort();
  claim('E23', '50 % in a second column means two places: a table takes it of the column, a placed element of the column and its gutter',
      xs.length == 4 && (xs[3] - xs[2]).abs() > 2, xs.map((x) => x.toStringAsFixed(1)).join(', '));
  final roll = '<report-layout page="Roll80" margin="4mm"><body><text>x</text></body></report-layout>';
  final rollMark = textPositions(await buildLayoutPdf(document: renderLayoutDocument(roll, const {}), data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold, watermark: 'COPY', signature: 'abc', signatureLabel: 'Signature'));
  claim('E25', 'a roll prints neither the watermark nor the signature', rollMark.length == 1, 'texts: ${rollMark.length}');

  // ---- the bands
  RenderedReport? bands(String b, Map<String, Object?> d, {String c = ''}) => renderReportBands(bands: ReportBands(header: '', body: b, footer: '', continuation: c), data: d);
  claim('E26', 'a | in a value turns a text line into a table row', bands('{{ note }}', {'note': 'A | B'})!.body.single is ReportTableRow, bands('{{ note }}', {'note': 'A | B'})!.body.single);
  claim('E27', 'a value that starts with # becomes a title', bands('{{ note }}', {'note': '# 12 rue X'})!.body.single is ReportHeading, bands('{{ note }}', {'note': '# 12 rue X'})!.body.single);
  claim('E28', 'a value --- becomes a red line', bands('{{ note }}', {'note': '---'})!.body.single is ReportDivider, bands('{{ note }}', {'note': '---'})!.body.single);
  claim('E29', '** inside a value disappears', (bands('{{ note }}', {'note': '2 ** 3'})!.body.single as ReportText).text == '2  3', (bands('{{ note }}', {'note': '2 ** 3'})!.body.single as ReportText).text);
  final broken = bands('{{ line }} | {{ amount }}', {'line': 'Room\nTuesday', 'amount': '10'})!.body;
  claim('E30', 'a value of two lines tears its table row in two', broken.length == 2, broken.map((b) => b is ReportTableRow ? 'row${b.cells}' : b is ReportText ? 'text(${b.text})' : '$b').join(' , '));
  claim('E31', 'pictures of the continuation are not asked for', reportImageRefs(bands('x', const {}, c: '![logo]')!).isEmpty, reportImageRefs(bands('x', const {}, c: '![logo]')!));
  final loop = bands('{% for l in lines %}\n{{ l.a }} | {{ l.b }}\n{% endfor %}', {'lines': [{'a': '1', 'b': '2'}, {'a': '3', 'b': '4'}, {'a': '5', 'b': '6'}]})!.body;
  claim('E32', 'a loop written on lines of its own leaves a gap between its rows', loop.whereType<ReportSpacer>().isNotEmpty, loop.map((b) => b.runtimeType).join(','));
  // ---- rows of a band, on paper
  Future<List<InkAt>> bandInk(String b) async => textPositions(await buildLayoutPdf(document: renderLayoutDocument(layout('<body><markup>$b</markup></body>'), const {}), data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: base, boldFont: bold));
  final rows = await bandInk('Coffee | 1 | 2.00\nRoom | 1 | 12000.00');
  final firstRow = rows.where((i) => (i.yMm - rows.first.yMm).abs() < .5).map((i) => i.xMm).toList()..sort();
  final second = rows.where((i) => (i.yMm - rows.first.yMm).abs() >= .5).map((i) => i.xMm).toList()..sort();
  claim('E33', 'the middle column of two rows below each other does not line up', firstRow.length == 3 && second.length == 3 && (firstRow[1] - second[1]).abs() > 2,
      'x of the middle cell: ${firstRow[1].toStringAsFixed(1)} and ${second[1].toStringAsFixed(1)} mm');
  final wide = await bandInk('Label | ${List.filled(40, 'word').join(' ')}');
  final outside = wide.where((i) => i.xMm > 190).length;
  claim('E34', 'a long second cell runs out of the page', outside > 0, '$outside of ${wide.length} words start right of the margin (190 mm), the last at ${wide.map((i) => i.xMm).reduce((a, b) => a > b ? a : b).toStringAsFixed(0)} mm');

  // ---- a banded letter: the margins of the paper against those of the designer (20 mm)
  final letter = textPositions(await buildBandedLetterPdf(
    report: RenderedReport(header: parseReportMarkup('# Business'), body: parseReportMarkup('Text'), footer: const []),
    pageLabel: 'Page', documentTitle: 't', baseFont: base, boldFont: bold));
  claim('E35', 'a banded letter starts left of the 20 mm the designer and the previews draw', letter.first.xMm < 19, 'left edge ${letter.first.xMm.toStringAsFixed(1)} mm');

  // ---- a language of its own under a layout
  const t = InvoicePdfTemplate(header: 'base', layouts: {'invoice': '<report-layout/>'}, translations: {'fr': InvoicePdfTemplate(header: 'French header')});
  final french = t.forLocale('fr');
  claim('E36', 'bands written for one language never print once the document has a layout',
      french.header == 'French header' && resolveLayoutXml(template: french, kindId: 'invoice', letterStandard: true, bandsDesigned: true) == '<report-layout/>',
      'the French bands are there and the base layout is what prints');

  // ---- the field registry
  final wrong = [
    for (final p in ReportPlaceholder.values)
      if (p.group == ReportFieldGroup.loops && p.fill != ReportPlaceholderFill.list) p.key,
  ];
  final overText = thrown(() => renderLayoutDocument(layout('<body>{% for m in status_members %}<text>{{ m.name }}</text>{% endfor %}</body>'), const {}));
  claim('E37', 'a loop over a list the document does not supply fails when the registry fills it with text',
      wrong.isNotEmpty && overText != null, 'list fields filled as text: $wrong; ${overText.toString().split('\n').first}');

  // ---- more about pages
  final low = await ink(layout('<header height="25mm"><text>Business</text><text x="0" y="40mm">low</text></header><recipient window="fr"/><body y="90mm"><text>b</text></body>', attrs: 'margin="20mm" margin-top="8mm"'), data);
  claim('E40', 'a placed element of the letterhead may stand below it, at the height of the envelope window',
      low.any((i) => i.page == 1 && i.xMm < 100 && i.yMm > 45 && i.yMm < 90), low.where((i) => i.page == 1 && i.xMm < 100).map((i) => i.yMm.toStringAsFixed(1)).join(', '));
  Future<Object?> banded(String body) => thrownAsync(() async => buildBandedLetterPdf(
    report: RenderedReport(header: parseReportMarkup('# Business'), body: parseReportMarkup(body), footer: const []),
    pageLabel: 'Page', documentTitle: 't', baseFont: base, boldFont: bold));
  final bandColumns = await banded(':::\n${List.generate(80, (i) => 'line $i').join('\n')}\n|||\nright\n:::');
  claim('E41', 'columns of a band longer than a page make the letter fail, and nothing stands in for it', bandColumns != null, first(bandColumns));
  final rightBody = await ink(layout('<body><text align="right">right</text></body>'), const {});
  final rightColumn = await ink(layout('<body><columns><column><text align="right">right</text></column><column><text>x</text></column></columns></body>'), const {});
  final rightBox = await ink(layout('<body><box><text align="right">right</text></box></body>'), const {});
  claim('E44', 'the alignment of a text does nothing straight in the body and in a column, and works in a box',
      rightBody.first.xMm < 21 && rightColumn.first.xMm < 21 && rightBox.first.xMm > 150, 'left edges ${rightBody.first.xMm.toStringAsFixed(1)}, ${rightColumn.first.xMm.toStringAsFixed(1)}, ${rightBox.first.xMm.toStringAsFixed(1)} mm');

  final marker = renderReportBands(bands: const ReportBands(header: '# {{ workspace }}\n> {{ client_address }}', body: 'x'), data: const {'workspace': '', 'client_address': ''})!;
  claim('E45', 'an empty value leaves its marker on the paper', '${marker.header.whereType<ReportText>().map((t) => t.text)}' == '(#, >)', marker.header.whereType<ReportText>().map((t) => t.text).toList());
  Future<int> pages(List<ReportBlock> body) async => count(latin1.decode(await buildBandedLetterPdf(
    report: RenderedReport(header: parseReportMarkup('# Business'), body: body, footer: const []), pageLabel: 'Page', documentTitle: 't', baseFont: base, boldFont: bold)), '/Type/Page/');
  final none = await pages(const []), one = await pages(parseReportMarkup('x'));
  claim('E46', 'a report whose body is empty is a file without a page', none == 0 && one == 1, '$none pages, with one line $one');

  print('\n$holds hold, $fails do not');
}

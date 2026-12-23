// Probe (evidence, not for master): the repairs the issue proposes, tried on the library itself.
import 'dart:io';
import 'dart:typed_data';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:liquify/liquify.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

void claim(String id, String what, bool holds, Object? measured) => print('${holds ? 'HOLDS' : 'FALSE'}  $id  $what\n         measured: $measured');
ByteData file(String p) => ByteData.sublistView(File(p).readAsBytesSync());

Future<void> main() async {
  final base = pw.Font.ttf(file('assets/fonts/Roboto-Regular.ttf')), bold = pw.Font.ttf(file('assets/fonts/Roboto-Bold.ttf'));
  final theme = pw.ThemeData.withFont(base: base, bold: bold);
  Future<int> pages(List<pw.Widget> body) async {
    final doc = pw.Document()..addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, theme: theme, build: (_) => body));
    await doc.save();
    return doc.document.pdfPageList.pages.length;
  }
  pw.Column lines(String name, int n) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [for (var i = 0; i < n; i++) pw.Text('$name $i')]);

  Object? asRow;
  try { asRow = await pages([pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Expanded(child: lines('left', 80)), pw.Expanded(child: lines('right', 100))])]); } on Object catch (e, _) { asRow = '$e'.split('\n').first; }
  claim('F1', 'columns as pw.Partitions go on to the next page where a pw.Row fails', await pages([pw.Partitions(children: [pw.Partition(child: lines('left', 80)), pw.Partition(child: lines('right', 100))])]) == 2,
      'Row: $asRow; Partitions: ${await pages([pw.Partitions(children: [pw.Partition(child: lines('left', 80)), pw.Partition(child: lines('right', 100))])])} pages');

  final scaffold = '{% for v in vat %}{{ v.rate }} | {{ v.net }} | {{ v.amount }}{% endfor %}';
  final vat = {'vat': [{'rate': '20 %', 'net': '80', 'amount': '16'}, {'rate': '5 %', 'net': '20', 'amount': '1'}]};
  final block = parseReportMarkup(Template.parse(scaffold, data: vat).render());
  claim('E38', 'a list chosen in the field picker prints all its rows as one row', block.length == 1, [for (final b in block) b is ReportTableRow ? b.cells : b]);

  claim('E39', 'a fault in the continuation strip has no message', reportBandsError(bands: const ReportBands(header: 'x', continuation: '{% if %}'), data: const {}) == null && renderReportBands(bands: const ReportBands(header: 'x', continuation: '{% if %}'), data: const {}) == null,
      'the report is null, the reason too');

  // one line of protection for values: characters that mean something at this place are carried as private signs
  const signs = {'|': '\uE000', '#': '\uE001', '>': '\uE002', '*': '\uE003', '=': '\uE004', '-': '\uE005', '!': '\uE006', ':': '\uE007'};
  String guard(String v) => signs.entries.fold(v, (s, e) => s.replaceAll(e.key, e.value));
  String open(String v) => signs.entries.fold(v, (s, e) => s.replaceAll(e.value, e.key));
  String show(String source, String value) {
    final b = parseReportMarkup(Template.parse(source, data: {'v': guard(value)}).render()).single;
    return open(b is ReportText ? 'text(${b.text})' : b is ReportTableRow ? 'row${b.cells}' : '$b');
  }
  claim('F2', 'values with | # --- ** print as they are when they are guarded before filling and opened after reading', show('{{ v }}', 'A | B') == 'text(A | B)' && show('{{ v }}', '# 5') == 'text(# 5)' && show('{{ v }}', '---') == 'text(---)' && show('x | {{ v }}', '2 ** 3') == 'row[x, 2 ** 3]',
      [show('{{ v }}', 'A | B'), show('{{ v }}', '# 5'), show('{{ v }}', '---'), show('x | {{ v }}', '2 ** 3')]);
  exit(0);
}

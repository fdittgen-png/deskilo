// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A value never changes the design it stands in: the name of a customer, an address, a note of a line print as they
// were typed, in the bands and in a layout.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo_document_model/layout_model.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

/// The body of a report whose only band is [band], filled with [data].
List<ReportBlock> _body(String band, Map<String, Object?> data) =>
    renderReportBands(bands: ReportBands(body: band), data: data)!.body;

/// The only element of the body of a layout that holds [inner], filled with [data].
LayoutElement _element(String inner, Map<String, Object?> data) =>
    renderLayoutDocument('<report-layout><body>$inner</body></report-layout>', data).body.children.single;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a bar, a hash, three dashes and two stars in a value are text', () {
    for (final value in ['A | B', '# 12 rue X', '---', '2 ** 3']) {
      expect(_body('{{ note }}', {'note': value}).single, isA<ReportText>().having((t) => t.text, 'text', value));
    }
  });

  test('a value of two lines stays in its row', () {
    final row = _body('{{ line }} | {{ amount }}', {'line': 'Room\nTuesday', 'amount': '10'}).single;
    expect((row as ReportTableRow).cells, ['Room\nTuesday', '10']);
  });

  test('the values of a list are guarded too', () {
    final rows = _body('{% for l in lines %}{{ l.label }} | {{ l.amount }}\n{% endfor %}',
        {'lines': [{'label': 'Desk | window', 'amount': '10'}]});
    expect((rows.single as ReportTableRow).cells, ['Desk | window', '10']);
  });

  test('the own wording of the owner belongs to the design: its markup counts, in the bands and in a layout', () {
    final data = withOwnerTexts(const {'note': '# 5'}, const {'terms': '# Terms & more\n> Pay | in 14 days'});
    final blocks = _body('{{ text.terms }}\n{{ note }}', data);
    final markup = _element('<markup>{{ text.terms }}\n{{ note }}</markup>', data) as LayoutMarkup;
    for (final said in [blocks, parseReportMarkup(markup.source)]) {
      expect((said[0] as ReportHeading).text, 'Terms & more');
      expect(said[1], isNot(isA<ReportText>()));
      expect((said.last as ReportText).text, '# 5');
    }
    final text = _element('<text>{{ text.terms }}</text>', data) as LayoutText;
    expect(text.text, '# Terms & more\n> Pay | in 14 days');
  });

  test('an empty value leaves no marker behind', () {
    expect(_body('# {{ workspace }}\n> {{ client_address }}\n= {{ note }}\nx', const {}), hasLength(1));
  });

  test('a layout prints the value in a text, a cell and its band markup', () {
    const value = '> A | B & <C>';
    expect((_element('<text>{{ note }}</text>', {'note': value}) as LayoutText).text, value);
    expect((_element('<text>{{ note }}</text>', {'note': 'one\n\n# two'}) as LayoutText).text, 'one\n# two');
    final table = _element('<table><row><cell>{{ note }}</cell></row></table>', {'note': value}) as LayoutTable;
    expect(table.rows.single.cells.single.text, value);
    final markup = _element('<markup>{{ note }} | 10</markup>', {'note': value}) as LayoutMarkup;
    expect((parseReportMarkup(markup.source).single as ReportTableRow).cells, [value, '10']);
    final image = _element('<image name="{{ picture }}"/>', {'picture': 'plan | two'}) as LayoutImage;
    expect(image.name, 'plan | two');
  });

  test('the address window prints the plain name and address', () async {
    final data = {'client_name': '# A | B', 'client_address': '--- 1\nTown'};
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bytes = await buildLayoutPdf(
      document: renderLayoutDocument(
          '<report-layout><recipient window="fr"/><body y="90mm"><text>x</text></body></report-layout>', data),
      data: data, documentTitle: 't', pageLabel: 'Page', baseFont: font, boldFont: font);
    expect(pdfPageLines(bytes).single, allOf(contains('# A | B'), contains('--- 1')));
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The printed work list of a project: the sheet says what the page shows and nothing the person may not read, and the PDF
// writes all of it, with its headings and its number on every page.
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart' show pageStreams, textPositions;
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_work_columns.dart';
import 'package:deskilo/features/projects/domain/project_work_filter.dart';
import 'package:deskilo/features/projects/domain/project_work_pdf.dart';
import 'package:deskilo/features/projects/domain/project_work_report.dart';
import 'package:deskilo/features/projects/domain/project_work_sheet.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart' show Paper;
import 'package:deskilo_document_pdf/paper_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw show Font;

/// An hour of work called [id].
ProjectEntry _time(String id, {int minutes = 60, String label = 'Design', num? sell = 80}) => ProjectEntry(
  id: id,
  project: 'p-1',
  kind: ProjectKind.time,
  label: label,
  day: '2026-12-21',
  minutes: minutes,
  sell: sell == null ? null : projectAmount(sell),
  costNet: projectAmount(40),
  supplier: 's-1',
  state: sell == null ? ProjectEntryState.notBillable : ProjectEntryState.ready,
);

/// The sheet of [entries] for a person who reads the costs or not.
ProjectWorkSheet _sheet(List<ProjectEntry> entries, {bool seesCost = true, bool milestones = false}) => ProjectWorkSheet(
  business: 'Atelier',
  title: 'Website',
  head: const [('Period', 'All dates'), ('Basis', 'By work day')],
  table: ProjectWorkTable.of(
    ProjectWorkReport.of(entries, const ProjectWorkFilter(), today: '2026-12-22', digits: 2, seesCost: seesCost),
    milestones: milestones,
    words: ProjectWorkWords(
      titleOf: (column) => column.name,
      kindOf: (e) => e.kind.name,
      personOf: (e) => e.worker ?? '',
      supplierOf: (e) => e.supplier ?? '',
      milestoneOf: (e) => e.milestone ?? '',
      quantityOf: (e) => '',
      stateOf: (e) => e.state?.name ?? '',
    ),
    formats: (
      day: (day) => day,
      time: (minutes) => '${minutes}min',
      money: (minor) => '${minor}c',
      price: projectAmountText,
    ),
  ),
  totals: const [('Hours', '61h')],
  notes: const ['Later'],
);

/// The PDF of [sheet] on [paper], in the fonts every reader has: their letters stand in the file as they are.
Future<List<String>> _pages(ProjectWorkSheet sheet, {Paper paper = Paper.a4}) async => pageStreams(
  await projectWorkPdf(
    sheet,
    paper: pdfPageFormatOf(paper),
    fonts: (base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()),
    pageLabel: 'Page',
  ),
);

void main() {
  test('a row says what the page says of it, and a cost only to who may read it', () {
    final sheet = _sheet([_time('t-1', minutes: 90)]);
    expect(sheet.table.headings, [
      'day', 'kind', 'description', 'person', 'minutes', 'quantity', 'price', 'net', 'state', 'supplier', 'cost', //
      'costWithVat',
    ]);
    expect(sheet.table.rows, [
      ['2026-12-21', 'time', 'Design', '', '90min', '', '80', '12000c', 'ready', 's-1', '6000c', ''],
    ]);

    final own = _sheet([_time('t-1', minutes: 90)], seesCost: false, milestones: true);
    expect(own.table.headings, [
      'day', 'kind', 'description', 'person', 'milestone', 'minutes', 'quantity', 'price', 'net', 'state', //
    ]);
    expect(own.table.rows.single, isNot(contains('s-1')));
    expect(own.table.rows.single, isNot(contains('6000c')));
  });

  test('hours without a price are printed with their cost, and with no price', () async {
    final sheet = _sheet([_time('t-1', minutes: 90, sell: null)]);
    expect(sheet.table.rows, [
      ['2026-12-21', 'time', 'Design', '', '90min', '', '', '', 'notBillable', 's-1', '6000c', ''],
    ]);
    final page = (await _pages(sheet)).single;
    expect(page, contains('(notBillable)'));
    expect(RegExp(r'\(\d+c\)').allMatches(page), hasLength(1), reason: 'only the cost is an amount');
  });

  test('the PDF writes the head, every row and the totals, and repeats the headings and the number of the page', () async {
    final pages = await _pages(_sheet([for (var i = 0; i < 60; i++) _time('t-$i', label: 'Row$i.')]));
    expect(pages.length, greaterThan(1));
    final all = pages.join();
    for (final word in ['Atelier', 'Website', 'Period', 'Basis', 'Hours', '61h', 'Later']) {
      expect(all, contains('($word)'), reason: word);
    }
    for (var i = 0; i < 60; i++) {
      expect('(Row$i.)'.allMatches(all), hasLength(1), reason: 'row $i');
    }
    for (final (i, page) in pages.indexed) {
      expect(page, contains('(description)'));
      expect(page, contains('(${i + 1}/${pages.length})'));
    }
    expect(pages.last, contains('(61h)'));
  });

  test('the totals stay together, wherever the last row ends', () async {
    for (var rows = 14; rows < 40; rows++) {
      final sheet = _sheet([for (var i = 0; i < rows; i++) _time('t-$i')]);
      final pages = await _pages(
        ProjectWorkSheet(
          business: sheet.business,
          title: sheet.title,
          head: sheet.head,
          table: sheet.table,
          totals: const [('First', '1h'), ('Second', '2h'), ('Third', '3h')],
          notes: const [],
        ),
      );
      final first = pages.indexWhere((page) => page.contains('(First)'));
      expect(pages[first], contains('(Third)'), reason: '$rows rows');
    }
  });

  test('nothing stands outside the sheet, also on US Letter with the longest texts', () async {
    final sheet = _sheet([_time('t-1', label: 'A long description of what was done ' * 20)], milestones: true);
    for (final paper in [Paper.a4, Paper.letter]) {
      final bytes = await projectWorkPdf(
        sheet,
        paper: pdfPageFormatOf(paper),
        fonts: (base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()),
        pageLabel: 'Page',
      );
      // the paper lies on its side: its height is the width of the sheet
      for (final ink in textPositions(bytes, paper: paper)) {
        expect(ink.xMm, inInclusiveRange(0, paper.heightMm), reason: paper.name);
      }
    }
  });
}

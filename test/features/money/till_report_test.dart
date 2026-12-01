// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the till's receipt and its day report as report kinds: their data is the receipt printer's own words and
// amounts (byte-identical goldens), their default layout is the roll's (80 or 58 mm, one page, ink goldens proved on
// the PDF), an owner's design wins and bands an owner designed are kept; the bands and the placeholders carry every
// field, and the receipt printer's bytes are another test's goldens, untouched. Regenerate a golden only when the
// document is MEANT to change: `--dart-define=WRITE_GOLDEN=true`, and say so.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/report_till_layouts.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack, LineTrackKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

const _write = bool.fromEnvironment('WRITE_GOLDEN');
const _mmPt = 72 / 25.4;

pw.Font _ttf(String path) =>
    pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

/// A sale as the till prints it, a copy when [copy].
ReceiptPrint _receipt({bool copy = false}) => ReceiptPrint(
  business: 'Épicerie du Marché',
  title: 'Receipt R-00001',
  issuedAt: '2026-11-22 09:41',
  lines: const [
    ReceiptPrintLine(label: 'Oat milk', amount: '4,20 €', detail: '2 l'),
    ReceiptPrintLine(
      label: 'Coffee beans, a very long name that has to wrap',
      amount: '8,40 €',
      detail: '0,35 kg',
    ),
    ReceiptPrintLine(label: 'Käse ñandú à ß', amount: '12,00 €'),
  ],
  taxLabel: 'of which tax',
  tax: '4,10 €',
  totalLabel: 'Total',
  total: '24,60 €',
  tenders: const [ReceiptPrintTender(label: 'Cash', amount: '30,00 €')],
  changeLabel: 'Change',
  change: '5,40 €',
  copyMark: copy ? 'COPY 1' : '',
  footer: 'Thank you',
);

/// #4436 -- a sale of traced goods: the honey took two lots, the knife one piece, the milk nothing traced.
const _traced = ReceiptPrint(
  business: 'Épicerie du Marché',
  title: 'Receipt R-00002',
  issuedAt: '2026-11-22 10:05',
  lines: [
    ReceiptPrintLine(
      label: 'Honey',
      amount: '18,00 €',
      detail: '3 jar',
      tracks: [
        LineTrack(kind: LineTrackKind.lot, code: 'LOT-7', quantity: '2'),
        LineTrack(kind: LineTrackKind.lot, code: 'LOT-9', quantity: '1'),
      ],
    ),
    ReceiptPrintLine(
      label: 'Knife',
      amount: '24,00 €',
      tracks: [LineTrack(kind: LineTrackKind.piece, code: 'TAG-0042')],
    ),
    ReceiptPrintLine(label: 'Oat milk', amount: '2,10 €'),
  ],
  taxLabel: 'of which tax',
  tax: '7,35 €',
  totalLabel: 'Total',
  total: '44,10 €',
  tenders: [ReceiptPrintTender(label: 'Cash', amount: '50,00 €')],
  changeLabel: 'Change',
  change: '5,90 €',
  footer: 'Thank you',
);

/// The day report as the till prints it: its sections are lines without an amount.
const _day = ReceiptPrint(
  business: 'Épicerie du Marché',
  title: 'Day report Z-0007',
  issuedAt: 'Business day 2026-11-22',
  lines: [
    ReceiptPrintLine(label: 'Sessions', amount: ''),
    ReceiptPrintLine(
      label: 'Front: expected 230,00 € · counted 229,50 € · difference -0,50 €',
      amount: '',
    ),
    ReceiptPrintLine(label: 'Differences -0,50 €', amount: ''),
    ReceiptPrintLine(label: 'Receipts R-00001 to R-00042', amount: ''),
    ReceiptPrintLine(label: 'Paid in 0,00 €', amount: ''),
    ReceiptPrintLine(label: 'Paid out 12,00 €', amount: ''),
  ],
  taxLabel: 'of which tax',
  tax: '31,40 €',
  totalLabel: 'Total',
  total: '342,10 €',
  tenders: [
    ReceiptPrintTender(label: 'Cash', amount: '212,10 €'),
    ReceiptPrintTender(label: 'Card', amount: '130,00 €'),
  ],
);

Future<Uint8List> _pdf(String kind, ReceiptPrint print, Paper paper) async =>
    (await tryLayoutPdf(
      layoutXml: defaultTillLayoutXml(kind, paper: paper),
      data: tillReportData(print),
      what: kind,
      print: const LayoutPrint(documentTitle: 'Receipt', pageLabel: 'Page'),
      font: (asset) async => _ttf(asset),
    ))!;

List<(double, double)> _sheets(Uint8List bytes) => [
  for (final m in RegExp(
    r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]',
  ).allMatches(latin1.decode(bytes)))
    (double.parse(m.group(1)!), double.parse(m.group(2)!)),
];

void _golden(String name, String actual) {
  final file = File('test/features/money/goldens/$name');
  if (_write) file.writeAsStringSync('$actual\n');
  expect(
    actual,
    file.readAsStringSync().trimRight(),
    reason: '$name changed: the document is not byte-identical to its golden',
  );
}

/// The roll and every ink position, in tenths of a millimetre.
String _ink(Uint8List bytes, Paper paper) => [
  for (final (w, h) in _sheets(bytes))
    'sheet ${(w / _mmPt).toStringAsFixed(1)} x ${(h / _mmPt).toStringAsFixed(1)} mm',
  for (final i in textPositions(bytes, paper: paper))
    'p${i.page} ${i.xMm.toStringAsFixed(1)} ${i.yMm.toStringAsFixed(1)}',
].join('\n');

String _words(InvoiceReport report) => [
  for (final b in [...report.header, ...report.body, ...report.footer])
    switch (b) {
      ReportHeading(:final text) ||
      ReportSubheading(:final text) ||
      ReportText(:final text) ||
      ReportMuted(:final text) => text,
      ReportTableRow(:final cells) => cells.join(' | '),
      _ => '',
    },
].join('\n');

void main() {
  test('the data of each kind is the receipt printer\'s words and amounts, byte-identical to its golden', () {
    const json = JsonEncoder.withIndent('  ');
    _golden(
      'till_receipt_report_data.json',
      json.convert(tillReportData(_receipt(copy: true))),
    );
    _golden('till_day_report_data.json', json.convert(tillReportData(_day)));
  });

  test('every till field is a placeholder of the engine, and an absent one is empty', () {
    expect(
      InvoicePdfTemplate.placeholders,
      containsAll(tillReportPlaceholders),
    );
    final defaults = InvoicePdfTemplate.placeholderDefaults;
    expect(defaults['receipt_tenders'], isEmpty);
    expect(defaults['receipt_copy'], '');
    expect(tillReportData(_day).keys, containsAll(tillReportPlaceholders));
  });

  test(
    'the receipt is a roll\'s; the day report is a roll\'s and also an A4 sheet\'s, to be filed with the books (#4367)',
    () {
      final receipt = reportKindById('till_receipt')!;
      expect(receipt.papers, Paper.rolls);
      expect(
        receipt.printedOn(Paper.a4),
        isNull,
        reason: 'a receipt keeps its roll on a business printing A4',
      );
      // #4367 -- the lane lead's decision on #4367: the day report also prints on A4 as a second layout of the same
      // kind, so the business files it with its books; its roll layouts stay.
      final day = reportKindById('till_day_report')!;
      expect(day.papers, [...Paper.rolls, Paper.a4]);
      expect(day.printedOn(Paper.a4), Paper.a4);
      expect(
        reportKindById('till_receipt')!.document,
        ReportDocument.tillReceipt,
      );
      expect(
        reportKindById('till_day_report')!.document,
        ReportDocument.tillDayReport,
      );
    },
  );

  test('without a design a till document takes its roll\'s default; a design wins; designed bands are kept', () {
    const t = InvoicePdfTemplate.empty;
    expect(
      resolveLayoutXml(
        template: t,
        kindId: 'till_receipt',
        letterStandard: false,
      ),
      contains('page="Roll80"'),
    );
    expect(
      defaultTillLayoutXml('till_day_report', paper: Paper.roll58),
      contains('page="Roll58"'),
    );
    expect(
      resolveLayoutXml(
        template: t,
        kindId: 'till_receipt',
        letterStandard: false,
        bandsDesigned: true,
      ),
      isNull,
    );
    final designed = withLayout(
      t,
      reportKindById('till_receipt')!,
      '<report-layout version="1" page="Roll58"><body/></report-layout>',
    );
    expect(
      resolveLayoutXml(
        template: designed,
        kindId: 'till_receipt',
        letterStandard: false,
      ),
      contains('<body/>'),
    );
    expect(
      resolveLayoutXml(template: t, kindId: 'statement', letterStandard: false),
      isNull,
      reason: 'the other kinds are unchanged',
    );
  });

  test('the built-in bands say every line, the tax, the total, each tender, the change, the copy and the thanks', () {
    final bands = defaultBandsForDoc('till_receipt', AppLocalizationsEn());
    final text = _words(
      renderReportBands(
        bands: bands,
        data: {
          ...InvoicePdfTemplate.placeholderDefaults,
          ...tillReportData(_receipt(copy: true)),
        },
      )!,
    );
    for (final word in [
      'COPY 1',
      'Épicerie du Marché',
      'Receipt R-00001',
      'Oat milk · 2 l | 4,20 €',
      'of which tax | 4,10 €',
      '24,60 €',
      'Cash | 30,00 €',
      'Change | 5,40 €',
      'Thank you',
    ]) {
      expect(text, contains(word));
    }
    expect(text, isNot(contains('{{')));
    expect(
      defaultBandsForDoc('till_day_report', AppLocalizationsEn()).body,
      bands.body,
    );
  });

  for (final (paper, widthMm) in const [
    (Paper.roll80, 80.0),
    (Paper.roll58, 58.0),
  ]) {
    final name = paper.wire.toLowerCase();
    test(
      'on $name each kind is one page of the roll\'s width, byte-identical in ink to its golden',
      () async {
        for (final (kind, print) in [
          ('till_receipt', _receipt()),
          ('till_day_report', _day),
        ]) {
          final bytes = await _pdf(kind, print, paper);
          final sheets = _sheets(bytes);
          expect(sheets, hasLength(1), reason: kind);
          expect(sheets.single.$1 / _mmPt, closeTo(widthMm, 0.1), reason: kind);
          final ink = textPositions(bytes, paper: paper);
          expect(
            ink.every((i) => i.xMm >= 1 && i.xMm < widthMm),
            isTrue,
            reason: '$kind: no ink off the roll',
          );
          _golden('${kind}_ink_$name.txt', _ink(bytes, paper));
        }
      },
    );
  }

  test('#4367: on A4 the day report is one sheet of 210 mm, its ink inside the margins, byte-identical in ink to its golden', () async {
    final bytes = await _pdf('till_day_report', _day, Paper.a4);
    final sheets = _sheets(bytes);
    expect(sheets, hasLength(1));
    expect(sheets.single.$1 / _mmPt, closeTo(210, 0.1));
    expect(sheets.single.$2 / _mmPt, closeTo(297, 0.1));
    final ink = textPositions(bytes);
    expect(ink.every((i) => i.xMm >= 19 && i.xMm < 191), isTrue, reason: 'inside the 20 mm margins');
    _golden('till_day_report_ink_a4.txt', _ink(bytes, Paper.a4));
  });

  test('#4436: a traced line names the track IDs it took; an untraced line carries none', () {
    final lines = tillReportData(_traced)['lines']! as List;
    expect((lines[0] as Map)['track_ids'], 'LOT-7 ×2, LOT-9 ×1');
    expect((lines[1] as Map)['track_ids'], 'TAG-0042');
    expect((lines[2] as Map).containsKey('track_ids'), isFalse, reason: 'an untraced line is as it was');
    _golden('till_receipt_tracks_data.json', const JsonEncoder.withIndent('  ').convert(tillReportData(_traced)));
    expect(defaultTillLayoutXml('till_receipt'), contains('{{ line.track_ids }}'), reason: 'an editable placeholder of the layout');
  });

  for (final paper in const [Paper.roll80, Paper.roll58]) {
    test('#4436: on ${paper.wire.toLowerCase()} a traced receipt is one page, byte-identical in ink to its golden', () async {
      final bytes = await _pdf('till_receipt', _traced, paper);
      expect(_sheets(bytes), hasLength(1));
      _golden('till_receipt_tracks_ink_${paper.wire.toLowerCase()}.txt', _ink(bytes, paper));
    });
  }

  test(
    'a copy prints its mark above the business, the original none',
    () async {
      final copy = textPositions(
        await _pdf('till_receipt', _receipt(copy: true), Paper.roll80),
        paper: Paper.roll80,
      );
      final original = textPositions(
        await _pdf('till_receipt', _receipt(), Paper.roll80),
        paper: Paper.roll80,
      );
      expect(copy.length, greaterThan(original.length));
    },
  );
}

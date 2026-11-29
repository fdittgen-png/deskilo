// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- a till roll (80 or 58 mm wide) is one page as long as what it carries: its width is the roll's, its height
// grows with the content and never shrinks the type, the text starts at the layout's margin, and a roll is never a
// business's sheet. Proved on the PDF, never on the widget tree.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _ttf(String path) =>
    pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

const _mmPt = 72 / 25.4;

/// A receipt of [lines] lines on [page], 3 mm from each side.
String _receipt(String page, int lines) =>
    '''<report-layout version="1" page="$page" margin="3mm" margin-top="4mm" margin-bottom="4mm">
  <header><text style="heading">The corner shop</text></header>
  <body>
    ${[for (var i = 1; i <= lines; i++) '<text>Item $i 1,00 EUR</text>'].join('\n    ')}
  </body>
  <footer><text style="small">Thank you</text></footer>
</report-layout>''';

Future<Uint8List> _render(String page, int lines) async => (await tryLayoutPdf(
  layoutXml: _receipt(page, lines),
  data: const {},
  what: 'till_receipt',
  print: const LayoutPrint(documentTitle: 'Receipt', pageLabel: 'Page'),
  font: (asset) async => _ttf(asset),
))!;

/// The sizes of the pages, in points.
List<(double, double)> _sheets(Uint8List bytes) => [
  for (final m in RegExp(
    r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]',
  ).allMatches(latin1.decode(bytes)))
    (double.parse(m.group(1)!), double.parse(m.group(2)!)),
];

void main() {
  for (final (paper, widthMm) in const [
    (Paper.roll80, 80.0),
    (Paper.roll58, 58.0),
  ]) {
    group('on ${paper.wire}', () {
      test('one page, the roll\'s width, as long as its content', () async {
        final short = _sheets(await _render(paper.wire, 5));
        final long = _sheets(await _render(paper.wire, 60));
        expect(short, hasLength(1));
        expect(long, hasLength(1), reason: 'a long receipt stays one page');
        expect(short.single.$1 / _mmPt, closeTo(widthMm, 0.1));
        expect(long.single.$1 / _mmPt, closeTo(widthMm, 0.1));
        expect(
          long.single.$2,
          greaterThan(short.single.$2 * 4),
          reason: 'sixty lines are longer than five',
        );
        expect(
          short.single.$2 / _mmPt,
          lessThan(80),
          reason: 'five lines take no A4 page',
        );
      });

      test('the text starts at the layout\'s margin, from the top of the roll, in reading order', () async {
        final ink = textPositions(await _render(paper.wire, 5), paper: paper);
        expect(ink, isNotEmpty);
        expect(
          ink.map((i) => i.xMm).reduce((a, b) => a < b ? a : b),
          closeTo(3, 0.6),
        );
        expect(
          ink.first.yMm,
          inInclusiveRange(4, 12),
          reason: 'the heading sits under the 4 mm top margin',
        );
        final ys = [for (final i in ink) i.yMm];
        expect(
          ys,
          orderedEquals([...ys]..sort()),
          reason: 'each line below the one before',
        );
      });

      test(
        'more lines never shrink the type: the line pitch is the same',
        () async {
          double pitch(List<InkAt> ink) => ink[3].yMm - ink[2].yMm;
          final short = textPositions(
            await _render(paper.wire, 5),
            paper: paper,
          );
          final long = textPositions(
            await _render(paper.wire, 60),
            paper: paper,
          );
          expect(pitch(long), closeTo(pitch(short), 0.05));
        },
      );
    });
  }

  test('a roll is a layout\'s paper, never a business\'s sheet', () {
    expect(Paper.sheets, [Paper.a4, Paper.letter]);
    expect(
      [
        for (final p in Paper.values)
          if (p.roll) p,
      ],
      [Paper.roll80, Paper.roll58],
    );
    expect(Paper.fromWire('Roll80'), Paper.roll80);
    expect(LayoutDocument.pageFormats, containsAll(['Roll80', 'Roll58']));
  });
}

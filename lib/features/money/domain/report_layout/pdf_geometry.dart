// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #873 — read a generated PDF back as MILLIMETRE positions.
//
// Every layout bug in this document has been invisible until something
// was printed and folded: an address 15 mm too high is behind cardboard,
// and nothing in a widget tree says so. So the conformance checks do not
// inspect widgets — they inflate the page's content stream, walk the
// drawing operators keeping the translation stack the way a viewer
// does, and report where ink actually landed on the sheet.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo_document_model/paper.dart';
import 'package:meta/meta.dart';

/// PostScript points per millimetre.
const double _mmPt = 72 / 25.4;

/// The height of A4, in points.
const double _a4HeightPt = 841.88976;

/// The height of [paper], in points.
double _heightPt(Paper paper) =>
    paper == Paper.a4 ? _a4HeightPt : paper.heightMm * _mmPt;

/// #4481 -- the height of each page of [bytes], in points, from its MediaBox: a roll's page is as long as its content.
List<double> _pageHeightsPt(Uint8List bytes) => [
  for (final m in RegExp(r'/MediaBox\s*\[\s*[-\d.]+\s+[-\d.]+\s+[-\d.]+\s+([-\d.]+)\s*\]').allMatches(String.fromCharCodes(bytes)))
    double.parse(m.group(1)!),
];

/// One piece of ink, positioned from the TOP-LEFT of the sheet in mm —
/// the way a spec is written and a ruler is used, not the way PDF
/// stores it.
class InkAt {
  const InkAt({required this.xMm, required this.yMm, required this.page});

  final double xMm;
  final double yMm;
  final int page;

  @override
  String toString() =>
      'p$page (${xMm.toStringAsFixed(1)}, ${yMm.toStringAsFixed(1)}) mm';
}

/// The drawing of every page in [bytes], inflated and in page order.
///
/// Only what a page names as its content is read. What merely looks like a drawing is none: the bytes of an embedded
/// font hold the letters of an operator by chance in one file of six, and such a font would count as a page.
@visibleForTesting
List<String> pageStreams(Uint8List bytes) {
  final raw = String.fromCharCodes(bytes);
  final starts = {
    for (final m in RegExp(r'^(\d+) 0 obj\b', multiLine: true).allMatches(raw)) int.parse(m.group(1)!): m.end,
  };
  String headOf(int id) => raw.substring(starts[id]!).split(RegExp(r'\bstream\r?\n|\bendobj\b')).first;
  String drawingOf(int id) {
    final from = raw.indexOf(RegExp(r'\n'), raw.indexOf('stream', starts[id]!)) + 1;
    final data = bytes.sublist(from, raw.indexOf('endstream', from));
    return String.fromCharCodes(headOf(id).contains('/FlateDecode') ? zlib.decode(data) : data);
  }

  final tree = starts.keys.map(headOf).firstWhere((head) => RegExp(r'/Type\s*/Pages\b').hasMatch(head));
  return [
    for (final page in _named(tree, 'Kids')) _named(headOf(page), 'Contents').map(drawingOf).join('\n'),
  ];
}

/// The objects that [key] names in the dictionary [head], one or a list of them.
Iterable<int> _named(String head, String key) {
  final value = RegExp('/$key\\s*(\\[[^\\]]*\\]|\\d+ 0 R)').firstMatch(head)?.group(1) ?? '';
  return RegExp(r'(\d+) 0 R').allMatches(value).map((m) => int.parse(m.group(1)!));
}

/// Every text run in the document, as sheet coordinates on [paper] (#3852).
///
/// Text is glyph-encoded by the embedded font, so the CONTENT cannot be
/// read back — only the position, which is the thing under test.
List<InkAt> textPositions(Uint8List bytes, {Paper paper = Paper.a4}) {
  final rollHeights = paper.roll ? _pageHeightsPt(bytes) : const <double>[];
  final found = <InkAt>[];
  final streams = pageStreams(bytes);
  for (var page = 0; page < streams.length; page++) {
    // a roll is measured from the top of its own page, as long as its content
    final heightPt = page < rollHeights.length ? rollHeights[page] : _heightPt(paper);
    final stack = <List<double>>[];
    var tx = 0.0, ty = 0.0, sx = 1.0, sy = 1.0;
    final token = RegExp(
      r'(q)\b|(Q)\b|'
      r'([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) cm|'
      r'([-\d.]+) ([-\d.]+) Td',
    );
    for (final m in token.allMatches(streams[page])) {
      if (m.group(1) != null) {
        stack.add([tx, ty, sx, sy]);
      } else if (m.group(2) != null) {
        if (stack.isNotEmpty) {
          final prev = stack.removeLast();
          tx = prev[0];
          ty = prev[1];
          sx = prev[2];
          sy = prev[3];
        }
      } else if (m.group(7) != null) {
        tx += sx * double.parse(m.group(7)!);
        ty += sy * double.parse(m.group(8)!);
        // A letterhead taller than its band is scaled into it; nothing of the layout is turned, only the watermark,
        // whose place is none that anybody measures.
        final a = double.parse(m.group(3)!), d = double.parse(m.group(6)!);
        if (a > 0 && d > 0 && double.parse(m.group(4)!) == 0 && double.parse(m.group(5)!) == 0) {
          sx *= a;
          sy *= d;
        }
      } else if (m.group(9) != null) {
        final x = tx + sx * double.parse(m.group(9)!);
        final y = ty + sy * double.parse(m.group(10)!);
        found.add(InkAt(
          xMm: x / _mmPt,
          // PDF measures up from the bottom; a spec measures down.
          yMm: (heightPt - y) / _mmPt,
          page: page + 1,
        ));
      }
    }
  }
  return found;
}

/// The pages on which the address field itself is painted.
///
/// The field is a positioned box, not text, so it is found by its exact
/// placement transform rather than by reading glyphs — which is also
/// the only way to tell "the recipient repeated" apart from "ordinary
/// content happens to sit at the same height".
List<int> addressFieldPages(
  Uint8List bytes, {
  required double leftEdgePt,
  required double topPt,
  required double heightPt,
  Paper paper = Paper.a4,
}) {
  // A `Positioned(left:, top:)` becomes a translate measured from the
  // bottom of the sheet.
  final yPt = _heightPt(paper) - topPt - heightPt;
  final pages = <int>[];
  final streams = pageStreams(bytes);
  for (var page = 0; page < streams.length; page++) {
    for (final m in RegExp(r'1 0 0 1 ([-\d.]+) ([-\d.]+) cm')
        .allMatches(streams[page])) {
      final x = double.parse(m.group(1)!);
      final y = double.parse(m.group(2)!);
      if ((x - leftEdgePt).abs() < 0.5 && (y - yPt).abs() < 0.5) {
        pages.add(page + 1);
        break;
      }
    }
  }
  return pages;
}

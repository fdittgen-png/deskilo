// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the measuring of a printed page takes for a page.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

/// A file whose objects are [objects], by their number: the dictionary, and the stream of those that have one.
Uint8List _file(Map<int, (String head, String? stream)> objects) {
  final out = BytesBuilder()..add(latin1.encode('%PDF-1.7\n'));
  for (final MapEntry(key: id, value: (head, stream)) in objects.entries) {
    out.add(latin1.encode('$id 0 obj\n<<$head>>\n'));
    if (stream != null) {
      out
        ..add(latin1.encode('stream\n'))
        ..add(head.contains('FlateDecode') ? zlib.encode(latin1.encode(stream)) : latin1.encode(stream))
        ..add(latin1.encode('\nendstream\n'));
    }
    out.add(latin1.encode('endobj\n'));
  }
  return out.takeBytes();
}

void main() {
  test('a font that holds the letters of a drawing is no page, and the pages come in their own order', () {
    final bytes = _file({
      1: ('/Filter/FlateDecode', 'glyphs 1 2 Td and 1 0 0 1 5 5 cm'),
      2: ('/Type/Page/MediaBox[0 0 595 842]/Contents 5 0 R', null),
      3: ('/Type/Pages/Kids[4 0 R 2 0 R]/Count 2', null),
      4: ('/Type/Page/MediaBox[0 0 595 842]/Contents[6 0 R 7 0 R]', null),
      5: ('/Filter/FlateDecode', 'BT 20 30 Td ET'),
      6: ('/Filter/FlateDecode', 'BT 1 2 Td ET'),
      7: ('/Length 12', 'BT 3 4 Td ET'),
    });
    expect(pageStreams(bytes).map((s) => s.trim()), ['BT 1 2 Td ET\nBT 3 4 Td ET', 'BT 20 30 Td ET']);
    expect(textPositions(bytes).map((ink) => ink.page), [1, 1, 2]);
  });

  test('a page without a drawing keeps its number', () {
    final bytes = _file({
      1: ('/Type/Pages/Kids[2 0 R 3 0 R]/Count 2', null),
      2: ('/Type/Page/MediaBox[0 0 595 842]', null),
      3: ('/Type/Page/MediaBox[0 0 595 842]/Contents 4 0 R', null),
      4: ('/Filter/FlateDecode', 'BT 20 30 Td ET'),
    });
    expect(textPositions(bytes).single.page, 2);
  });
}

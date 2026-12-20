// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every PDF draws its words through `PdfText`, which composes them to
// Unicode NFC and reports a character no embedded font can draw. A bare
// `pw.Text(` would print "Zoe" for a decomposed "Zoë" again, silently.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

void main() {
  test('no PDF code draws text through a bare pw.Text', () {
    final hits = scanLines(
      handWrittenDartFilesIn([
        'lib',
        'tool',
        for (final package in directoryNames('packages'))
          if (directoryAt('packages/$package/lib').existsSync())
            'packages/$package/lib',
      ]).where(
        (f) => !f.path.endsWith('deskilo_document_pdf/lib/pdf_text.dart'),
      ),
      (line) => line.contains('pw.Text('),
    );
    expect(
      hits,
      isEmpty,
      reason:
          'draw it as PdfText(…) (packages/deskilo_document_pdf/lib/'
          'pdf_text.dart):\n${hits.join('\n')}',
    );
  });
}

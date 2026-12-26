// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines required by law on the plain invoice sheet, where a design would have a place for each.
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:pdf/widgets.dart' as pw;

import 'invoice_pdf_style.dart';

/// [lines] one below the other under the totals, each free to go on to the next page; no lines take no room.
List<pw.Widget> sheetMentions(List<String> lines) => [
  if (lines.isNotEmpty) pw.SizedBox(height: 14),
  for (final line in lines) ...[
    PdfText(line, style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
    pw.SizedBox(height: 2),
  ],
];

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:pdf/widgets.dart' as pw;

import 'page_flow.dart';
import 'pdf_text.dart';
import 'report_page_footer.dart';

/// Shared pagination for letters and editable report covers. Header and
/// body flow down; the measured footer is anchored to the bottom margin.
/// Content taller than a page goes on to the next one or is refused with
/// `LayoutError.tooTall` ([PageFlow]).
pw.MultiPage reportFlowPage({
  required pw.PageTheme pageTheme,
  required String documentTitle,
  required String pageLabel,
  required pw.BuildListCallback body,
  required pw.BuildListCallback firstHeader,
  required pw.BuildListCallback footer,
  pw.BuildListCallback? continuation,
  bool numberFirstPage = false,
}) {
  final flow = PageFlow.on(pageTheme);
  List<pw.Widget> strip(pw.Context context) => continuation?.call(context) ?? _titleStrip(documentTitle);
  return pw.MultiPage(
    pageTheme: pageTheme,
    maxPages: endlessPages,
    header: (context) => _headOf(flow, context, context.pageNumber == 1 ? firstHeader(context) : strip(context)),
    footer: (context) => reportPageFooter(context,
        content: footer(context), pageLabel: pageLabel,
        numberFirstPage: numberFirstPage),
    build: (context) => flow.fit(context, body(context),
        head: strip(context), foot: [...footer(context), pageNumberBand()]),
  );
}

/// The strip of the pages after the first when the document brings none: its title over a line.
List<pw.Widget> _titleStrip(String documentTitle) => [
      PdfText(documentTitle, style: const pw.TextStyle(fontSize: 9)),
      pw.Divider(),
    ];

/// The [content] at the head of a new page, which [flow] counts.
pw.Widget _headOf(PageFlow flow, pw.Context context, List<pw.Widget> content) {
  flow.turn(context);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    mainAxisSize: pw.MainAxisSize.min,
    children: content,
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 / #2592 - draws a LayoutDocument on the paper of its page (#3852).
// The host supplies
// fonts, images, the recipient text and, optionally, a renderer for the
// `<markup>` bridge; nothing here knows an invoice.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'address_window.dart';
import 'layout_recipient_placement.dart';
import 'layout_text_style.dart';
import 'named_drawing.dart';
import 'page_flow.dart';
import 'paper_format.dart';
import 'pdf_text.dart';
import 'report_page_footer.dart';
import 'report_style.dart';

/// Draws the verbatim markup of a [LayoutMarkup] element.
typedef LayoutMarkupBuilder =
    List<pw.Widget> Function(String source, Map<String, Uint8List> images);

/// Renders [document] to pages of its paper (#3852).
///
/// [recipientName] and [recipientAddress] are the plain text the window
/// shows. The legal chrome the bands never templated — the
/// watermark and the digital signature — stays non-templated here too:
/// it is passed in, never designed.
Future<Uint8List> buildLayoutPdf({
  required LayoutDocument document,
  String recipientName = '',
  String recipientAddress = '',
  required String documentTitle,
  required String pageLabel,
  required pw.Font baseFont,
  required pw.Font boldFont,
  Map<String, Uint8List> images = const {},
  String watermark = '',
  String signatureLabel = '',
  String signature = '',
  // a report read as a whole numbers its first page too, a letter only the ones after it
  bool numberFirstPage = false,
  // what stands before the body and after it in every design; a [NamedDrawing] stands where the design places it
  List<pw.Widget> leadingBody = const [],
  List<pw.Widget> additionalBody = const [],
  // the file the pages go into, with its own metadata and attachments; null makes a plain one with the title
  pw.Document Function()? newDocument,
  // #2360 — a page after the document's own (the Swiss QR-bill).
  pw.Page? lastPage,
  // The host renders its own `<markup>` bridge; without one a
  // [LayoutMarkup] element draws nothing and says so in [diagnostics].
  LayoutMarkupBuilder? markup,
  List<String>? diagnostics,
}) async {
  final format = pdfPageFormatOf(document.paper);
  final measure = _measureOf(format, document.paper);
  final pageW = measure.width, pageH = measure.height;
  final margin = document.margin.resolve(pageW);
  // #902 — the letterhead sits near the top edge and the footer near the
  // bottom one; the text column keeps the side margin.
  final marginTop = document.topMargin.resolve(pageH);
  final marginBottom = document.bottomMargin.resolve(pageH);
  final contentW = pageW - 2 * margin, contentH = pageH - marginTop - marginBottom;
  final (:placed, :under) = drawingsOf(document, additionalBody);
  final ctx = _Box(contentW, contentH, images, placed, markup, diagnostics);

  final theme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);
  final place = RecipientPlacement(document, measure, contentH, marginTop,
      theme, (name: recipientName, address: recipientAddress));
  final windowOn = place.windowOn;
  final headerH = place.headerH;
  final bodyTop = place.bodyTop;
  final reserve = bodyTop == null
      ? 0.0
      : math.max(0.0, bodyTop - marginTop - (headerH ?? 0));

  final doc = newDocument?.call() ?? pw.Document(title: documentTitle);
  final markSize = math.min(120.0, 820 / math.max(watermark.length, 1));
  final flow = PageFlow(width: contentW, height: contentH);
  final footerH = document.footer.height?.resolve(contentH);

  doc.addPage(document.paper.roll
      ? pw.Page(
          pageFormat: format,
          theme: theme,
          margin: pw.EdgeInsets.fromLTRB(margin, marginTop, margin, marginBottom),
          build: (context) => _rollColumn(document, ctx, place, contentH, leadingBody, [
            ...under,
            ..._signatureOf(signatureLabel, signature),
          ], watermark),
        )
      : pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: format,
        theme: theme,
        margin: pw.EdgeInsets.fromLTRB(margin, marginTop, margin, marginBottom),
        buildBackground: windowOn ? _windowOf(place, recipientName, recipientAddress) : null,
        buildForeground: _watermarkOf(watermark, markSize),
      ),
      maxPages: endlessPages,
      header: _headerOf(document, ctx, headerH, reserve, contentH, flow),
      footer: (context) => reportPageFooter(context,
        pageLabel: pageLabel, numberFirstPage: numberFirstPage,
        content: [ctx.zone(document.footer, height: footerH, bottomAligned: true)],
      ),
      build: (context) => flow.fit(context, head: [_continuationOf(document, ctx, contentH)], foot: [
        ctx.zone(document.footer, height: footerH), pageNumberBand(),
      ], [
        ...place.recipientInFlow(),
        ...leadingBody,
        ...ctx.children(document.body.children, height: contentH),
        ...under,
        ..._signatureOf(signatureLabel, signature),
      ]),
    ),
  );
  if (lastPage != null) doc.addPage(lastPage);
  return doc.save();
}

/// #4481 -- a roll's page has no height of its own: lengths resolve against its paper's nominal one.
PdfPageFormat _measureOf(PdfPageFormat format, Paper paper) =>
    format.height.isFinite ? format : PdfPageFormat(format.width, paper.heightMm * PdfPageFormat.mm);

/// The digital [signature] under its [label], below a line; nothing for a document without one.
List<pw.Widget> _signatureOf(String label, String signature) => signature.isEmpty
    ? const []
    : [
        pw.SizedBox(height: 24),
        pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: reportHairline)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (final line in [label, signature])
                PdfText(line, style: const pw.TextStyle(fontSize: 7, color: reportMuted)),
            ],
          ),
        ),
      ];

/// #4481 -- a till roll is one page as long as what it carries: its header, the body and its footer in one column, and
/// the [watermark] as a line above and below them. Across a strip of any length no diagonal word could be read.
pw.Widget _rollColumn(LayoutDocument document, _Box ctx, RecipientPlacement place, double contentH,
        List<pw.Widget> leadingBody, List<pw.Widget> additionalBody, String watermark) =>
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        ..._rollMark(watermark),
        ctx.zone(document.header),
        ...place.recipientInFlow(),
        ...leadingBody,
        ...ctx.children(document.body.children, height: contentH),
        ...additionalBody,
        ctx.zone(document.footer, bottomAligned: true),
        ..._rollMark(watermark),
      ],
    );

/// The [watermark] as one bold line of a roll; nothing for a document without one.
List<pw.Widget> _rollMark(String watermark) => watermark.isEmpty
    ? const []
    : [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          child: PdfText(watermark,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: reportHeadingSize, fontWeight: pw.FontWeight.bold, color: reportInk)),
        ),
      ];

/// The letterhead on the first page (scaled into [headerH] when the window sets it, the body kept below [reserve]), the
/// continuation header on the others.
pw.BuildCallback _headerOf(LayoutDocument document, _Box ctx, double? headerH, double reserve, double contentH,
        PageFlow flow) =>
    (context) {
      flow.turn(context);
      return context.pageNumber > 1
        ? _continuationOf(document, ctx, contentH)
        : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (headerH == null)
                ctx.zone(document.header)
              else
                ctx.zone(document.header, height: headerH, clip: true, context: context),
              if (reserve > 0) pw.SizedBox(height: reserve),
            ],
          );
    };

/// The strip at the top of every page after the first.
pw.Widget _continuationOf(LayoutDocument document, _Box ctx, double contentH) =>
    ctx.zone(document.continuation, height: document.continuation.height?.resolve(contentH));

/// The recipient in the envelope window, on the first page only.
pw.BuildCallback _windowOf(RecipientPlacement place, String name, String address) => (context) => context.pageNumber != 1
    ? pw.SizedBox()
    : pw.FullPage(
        ignoreMargins: true,
        child: pw.Stack(children: [
          pw.Positioned(
            left: place.left,
            top: place.top,
            child: pw.SizedBox(
              width: place.width,
              height: place.height,
              child: addressWindowRecipient(name: name, address: address, fontSize: place.fontSize),
            ),
          ),
        ]),
      );

/// The watermark drawn across every page, or null when there is none.
pw.BuildCallback? _watermarkOf(String watermark, double markSize) => watermark.isEmpty
    ? null
    : (context) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Opacity(
            opacity: 0.5,
            child: pw.Center(
              child: pw.Transform.rotate(
                angle: math.pi / 4,
                child: PdfText(watermark,
                    style: pw.TextStyle(fontSize: markSize, color: PdfColors.grey400, fontWeight: pw.FontWeight.bold)),
              ),
            ),
          ),
        );

/// The name of [element] in a design, as the message of a refusal says it.
String _wordFor(LayoutElement element) => switch (element) {
      LayoutText() => LayoutXml.text,
      LayoutImage() => LayoutXml.image,
      LayoutRule() => LayoutXml.rule,
      LayoutSpacer() => LayoutXml.spacer,
      LayoutTable() => LayoutXml.table,
      LayoutBox() => LayoutXml.box,
      LayoutColumns() => LayoutXml.columns,
      LayoutMarkup() => LayoutXml.markup,
    };

/// The box an element resolves against: its parent's width and height,
/// and the image library.
class _Box {
  const _Box(this.w, this.h, this.images, this.drawings, this.markup, this.diagnostics);
  final double w;
  final double h;
  final Map<String, Uint8List> images;
  final Map<String, NamedDrawing> drawings;
  final LayoutMarkupBuilder? markup;
  final List<String>? diagnostics;

  _Box inner(double? w, double? h) =>
      _Box(w ?? this.w, h ?? this.h, images, drawings, markup, diagnostics);

  /// A zone: flowing children stacked, positioned children in a Stack
  /// of the zone's height — or, in a zone without one, tall enough for
  /// the lowest of them.
  ///
  /// A declared [height] is a MINIMUM. Content taller than it grows the
  /// zone; it is never dropped. A footer with one line too many used to
  /// vanish entirely — rule, bank block, reference, all of it — because
  /// the engine was handed a box the content did not fit, and a footer
  /// that is not there is worse than one that is a little tall. When
  /// [clip] is set the box IS fixed and taller content is scaled down as
  /// a whole: that is the page-1 letterhead, which must stop above the
  /// envelope window and still say everything it says.
  pw.Widget zone(
    LayoutZone zone, {
    double? height,
    bool clip = false,
    bool bottomAligned = false,
    pw.Context? context,
  }) {
    if (zone.isEmpty) return pw.SizedBox(height: height ?? 0);
    final fixed = height != null && clip;
    final widgets = children(zone.children, height: height ?? h, whole: fixed ? context : null);
    final column = pw.Column(
      mainAxisAlignment: bottomAligned ? pw.MainAxisAlignment.end : pw.MainAxisAlignment.start,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      mainAxisSize: pw.MainAxisSize.min,
      children: widgets,
    );
    if (height == null) return column;
    if (fixed) {
      // a margin that reaches down to the window leaves no letterhead
      if (height <= 0) return pw.SizedBox();
      return pw.SizedBox(
        height: height,
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: pw.Alignment.topLeft,
          child: pw.SizedBox(width: w, child: column),
        ),
      );
    }
    return pw.ConstrainedBox(
      constraints: pw.BoxConstraints(minHeight: height),
      child: column,
    );
  }

  /// The widgets of [elements]: those with a place of their own in one stack of at most [height], then the flowing ones,
  /// each under its name in the design. With [whole], the context of a page, the stack is as tall as what it holds, so
  /// that the caller can scale it.
  List<pw.Widget> children(List<LayoutElement> elements,
      {required double height, pw.Context? whole}) {
    final flowing = <pw.Widget>[];
    final positioned = <pw.Widget>[];
    var lowest = 0.0;
    for (final (i, el) in elements.indexed) {
      if (!el.frame.isPositioned) {
        flowing.add(placedAt('${_wordFor(el)}[${i + 1}]', element(el)));
        continue;
      }
      final x = el.frame.x?.resolve(w) ?? 0;
      final y = el.frame.y?.resolve(height) ?? 0;
      final ew = el.frame.w?.resolve(w);
      final eh = el.frame.h?.resolve(height);
      final placed = pw.SizedBox(width: ew ?? (w - x), height: eh, child: inner(ew, eh).element(el, sized: true));
      if (whole != null) placed.layout(whole, pw.BoxConstraints(maxWidth: w));
      lowest = math.max(lowest, y + (eh ?? placed.box?.height ?? reportBodySize * 1.4));
      positioned.add(pw.Positioned(left: x, top: y, child: placed));
    }
    return [
      if (positioned.isNotEmpty)
        pw.SizedBox(
          height: whole != null ? lowest : math.min(lowest, height),
          child: pw.Stack(children: positioned),
        ),
      ...flowing,
    ];
  }

  /// The widget that draws [el]; [sized] when its place already has the width and height of its frame.
  pw.Widget element(LayoutElement el, {bool sized = false}) {
    final widget = switch (el) {
      // a text is as wide as its words, so one that is not at the left needs the width of its place
      LayoutText(:final text, :final style, :final align, :final bold) when align != LayoutAlign.left && !sized =>
        pw.SizedBox(width: w, child: PdfText(text, textAlign: layoutTextAlign(align), style: layoutTextStyle(style, bold))),
      LayoutText(:final text, :final style, :final align, :final bold) =>
        PdfText(text, textAlign: layoutTextAlign(align), style: layoutTextStyle(style, bold)),
      LayoutImage(:final name) when drawings[name] != null => drawings[name]!,
      LayoutImage(:final name, :final fit, :final align) =>
        images[name] == null
            ? pw.SizedBox()
            : pw.Image(
                pw.MemoryImage(images[name]!),
                fit: switch (fit) {
                  LayoutFit.contain => pw.BoxFit.contain,
                  LayoutFit.cover => pw.BoxFit.cover,
                  LayoutFit.fill => pw.BoxFit.fill,
                },
                alignment: switch (align) {
                  LayoutAlign.left => pw.Alignment.centerLeft,
                  LayoutAlign.center => pw.Alignment.center,
                  LayoutAlign.right => pw.Alignment.centerRight,
                },
              ),
      LayoutRule() => pw.Container(
          margin: const pw.EdgeInsets.symmetric(vertical: 8),
          height: reportRuleThickness,
          color: reportAccent),
      LayoutSpacer(:final size) =>
        pw.SizedBox(height: size?.resolve(h) ?? reportSpacerSize),
      LayoutTable(:final columns, :final rows) => _table(columns, rows),
      LayoutBox(:final children) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: this.children(children, height: h)),
      LayoutColumns(:final columns) => PageColumns([
          for (final column in columns) inner(w / columns.length, null).children(column, height: h),
        ]),
      LayoutMarkup(:final source) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: _markup(source)),
    };
    // A flowing element with a width or height still honours it.
    if (sized || (el.frame.w == null && el.frame.h == null)) return widget;
    return pw.SizedBox(
      width: el.frame.w?.resolve(w),
      height: el.frame.h?.resolve(h),
      child: widget,
    );
  }

  List<pw.Widget> _markup(String source) {
    final build = markup;
    if (build == null) {
      diagnostics?.add('markup element has no renderer');
      return const [];
    }
    return build(source, images);
  }

  pw.Widget _table(List<LayoutColumn> columns, List<LayoutRow> rows) {
    final count = columns.isEmpty
        ? rows.fold(0, (m, r) => math.max(m, r.cells.length))
        : columns.length;
    return pw.Table(
      columnWidths: {
        for (var i = 0; i < count; i++)
          i: i < columns.length && columns[i].w != null
              ? (columns[i].w!.isRelative
                  ? pw.FractionColumnWidth(columns[i].w!.value / 100)
                  : pw.FixedColumnWidth(columns[i].w!.resolve(w)))
              : const pw.FlexColumnWidth(),
      },
      children: [
        for (final row in rows)
          pw.TableRow(children: [
            for (var i = 0; i < count; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: i < row.cells.length
                    ? PdfText(
                        row.cells[i].text,
                        textAlign: layoutTextAlign(row.cells[i].align ??
                            (i < columns.length
                                ? columns[i].align
                                : LayoutAlign.left)),
                        style: layoutTextStyle(LayoutStyle.body, row.bold),
                      )
                    : pw.SizedBox(),
              ),
          ]),
      ],
    );
  }
}

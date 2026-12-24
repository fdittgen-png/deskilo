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
import 'paper_format.dart';
import 'pdf_text.dart';
import 'report_page_footer.dart';
import 'report_style.dart';

/// Draws the verbatim markup of a [LayoutMarkup] element.
typedef LayoutMarkupBuilder =
    List<pw.Widget> Function(String source, Map<String, Uint8List> images);

/// A drawing the host adds to a document: an `<image>` of its [name] draws it
/// there; a design that names none gets it under its body.
class NamedDrawing extends pw.StatelessWidget {
  NamedDrawing(this.name, this.child);

  /// The name a design places it by, as it places a library picture.
  final String name;
  final pw.Widget child;

  @override
  pw.Widget build(pw.Context context) => child;
}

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
  List<pw.Widget> additionalBody = const [],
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
  final (:placed, :under) = _drawingsOf(document, additionalBody);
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

  final doc = pw.Document(title: documentTitle);
  final markSize = math.min(120.0, 820 / math.max(watermark.length, 1));

  doc.addPage(document.paper.roll
      ? pw.Page(
          pageFormat: format,
          theme: theme,
          margin: pw.EdgeInsets.fromLTRB(margin, marginTop, margin, marginBottom),
          build: (context) => _rollColumn(document, ctx, place, contentH, under),
        )
      : pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: format,
        theme: theme,
        margin: pw.EdgeInsets.fromLTRB(margin, marginTop, margin, marginBottom),
        buildBackground: windowOn ? _windowOf(place, recipientName, recipientAddress) : null,
        buildForeground: _watermarkOf(watermark, markSize),
      ),
      header: _headerOf(document, ctx, headerH, reserve, contentH),
      footer: (context) => reportPageFooter(context,
        pageLabel: pageLabel,
        content: [ctx.zone(document.footer,
            height: document.footer.height?.resolve(contentH), bottomAligned: true)],
      ),
      build: (context) => [
        ...place.recipientInFlow(),
        ...ctx.children(document.body.children, height: contentH),
        ...under,
        if (signature.isNotEmpty) ...[
          pw.SizedBox(height: 24),
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 6),
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: reportHairline)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                PdfText(signatureLabel,
                    style: const pw.TextStyle(
                        fontSize: 7, color: reportMuted)),
                PdfText(signature,
                    style: const pw.TextStyle(
                        fontSize: 7, color: reportMuted)),
              ],
            ),
          ),
        ],
      ],
    ),
  );
  if (lastPage != null) doc.addPage(lastPage);
  return doc.save();
}

/// The drawings among [additions] that [document] places by name, and what is left to stand under its body.
({Map<String, NamedDrawing> placed, List<pw.Widget> under}) _drawingsOf(
  LayoutDocument document,
  List<pw.Widget> additions,
) {
  final names = layoutImageNames(document);
  bool named(pw.Widget w) => w is NamedDrawing && names.contains(w.name);
  return (
    placed: {for (final w in additions.whereType<NamedDrawing>().where(named)) w.name: w},
    under: [...additions.where((w) => !named(w))],
  );
}

/// #4481 -- a roll's page has no height of its own: lengths resolve against its paper's nominal one.
PdfPageFormat _measureOf(PdfPageFormat format, Paper paper) =>
    format.height.isFinite ? format : PdfPageFormat(format.width, paper.heightMm * PdfPageFormat.mm);

/// #4481 -- a till roll is one page as long as what it carries: its header, the body and its footer in one column.
pw.Widget _rollColumn(LayoutDocument document, _Box ctx, RecipientPlacement place, double contentH,
        List<pw.Widget> additionalBody) =>
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        ctx.zone(document.header),
        ...place.recipientInFlow(),
        ...ctx.children(document.body.children, height: contentH),
        ...additionalBody,
        ctx.zone(document.footer, bottomAligned: true),
      ],
    );

/// The letterhead on the first page (cut at [headerH] when the window sets it, the body kept below [reserve]), the
/// continuation header on the others.
pw.BuildCallback _headerOf(LayoutDocument document, _Box ctx, double? headerH, double reserve, double contentH) =>
    (context) => context.pageNumber == 1
        ? pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (headerH == null)
                ctx.zone(document.header)
              else
                ctx.zone(document.header, height: headerH, clip: true, context: context),
              if (reserve > 0) pw.SizedBox(height: reserve),
            ],
          )
        : ctx.zone(document.continuation, height: document.continuation.height?.resolve(contentH));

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
  /// [clip] is set the box IS fixed and the overflow is cut instead:
  /// that is the page-1 letterhead, which must stop above the envelope
  /// window whatever it contains.
  pw.Widget zone(
    LayoutZone zone, {
    double? height,
    bool clip = false,
    bool bottomAligned = false,
    pw.Context? context,
  }) {
    if (zone.isEmpty) return pw.SizedBox(height: height ?? 0);
    var widgets = children(zone.children, height: height ?? h);
    if (height != null && clip && context != null) {
      // A clip path would hide the overflow on paper but the text
      // operators would still be in the file — a screen reader, a
      // search, or the conformance harness would all find a letterhead
      // "in the window". So the overflow is never emitted: children are
      // laid out one by one and kept only while they fit the box.
      widgets = _fitting(widgets, context, height);
    }
    final column = pw.Column(
      mainAxisAlignment: bottomAligned ? pw.MainAxisAlignment.end : pw.MainAxisAlignment.start,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      mainAxisSize: pw.MainAxisSize.min,
      children: widgets,
    );
    if (height == null) return column;
    if (clip) return pw.SizedBox(height: height, child: column);
    return pw.ConstrainedBox(
      constraints: pw.BoxConstraints(minHeight: height),
      child: column,
    );
  }

  /// The longest prefix of [widgets] whose laid-out heights fit [height]
  /// at this box's width.
  List<pw.Widget> _fitting(
      List<pw.Widget> widgets, pw.Context context, double height) {
    final kept = <pw.Widget>[];
    var used = 0.0;
    for (final widget in widgets) {
      widget.layout(context, pw.BoxConstraints(maxWidth: w));
      final own = widget.box?.height ?? 0;
      if (used + own > height + 0.01) break;
      used += own;
      kept.add(widget);
    }
    return kept;
  }

  List<pw.Widget> children(List<LayoutElement> elements,
      {required double height}) {
    final flowing = <pw.Widget>[];
    final positioned = <pw.Widget>[];
    var lowest = 0.0;
    for (final el in elements) {
      if (!el.frame.isPositioned) {
        flowing.add(element(el));
        continue;
      }
      final x = el.frame.x?.resolve(w) ?? 0;
      final y = el.frame.y?.resolve(height) ?? 0;
      final ew = el.frame.w?.resolve(w);
      final eh = el.frame.h?.resolve(height);
      lowest = math.max(lowest, y + (eh ?? reportBodySize * 1.4));
      positioned.add(pw.Positioned(
        left: x,
        top: y,
        child: pw.SizedBox(width: ew ?? (w - x), height: eh,
            child: inner(ew, eh).element(el, sized: true)),
      ));
    }
    return [
      if (positioned.isNotEmpty)
        pw.SizedBox(
          height: math.min(lowest, height),
          child: pw.Stack(children: positioned),
        ),
      ...flowing,
    ];
  }

  pw.Widget element(LayoutElement el, {bool sized = false}) {
    final widget = switch (el) {
      LayoutText(:final text, :final style, :final align, :final bold) =>
        PdfText(text, textAlign: _align(align), style: _style(style, bold)),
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
      LayoutColumns(:final columns) => pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < columns.length; i++)
              pw.Expanded(
                child: pw.Padding(
                  padding: pw.EdgeInsets.only(left: i == 0 ? 0 : 16),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    mainAxisSize: pw.MainAxisSize.min,
                    children: inner(w / columns.length, null)
                        .children(columns[i], height: h),
                  ),
                ),
              ),
          ],
        ),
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
                        textAlign: _align(row.cells[i].align ??
                            (i < columns.length
                                ? columns[i].align
                                : LayoutAlign.left)),
                        style: _style(LayoutStyle.body, row.bold),
                      )
                    : pw.SizedBox(),
              ),
          ]),
      ],
    );
  }
}

pw.TextAlign _align(LayoutAlign a) => switch (a) {
      LayoutAlign.left => pw.TextAlign.left,
      LayoutAlign.center => pw.TextAlign.center,
      LayoutAlign.right => pw.TextAlign.right,
    };

pw.TextStyle _style(LayoutStyle s, bool bold) => switch (s) {
      LayoutStyle.heading => pw.TextStyle(
          fontSize: reportHeadingSize,
          fontWeight: pw.FontWeight.bold,
          color: reportInk),
      LayoutStyle.subheading => pw.TextStyle(
          fontSize: reportSubheadingSize,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: reportSubheadingTracking,
          color: reportMuted),
      LayoutStyle.body => pw.TextStyle(
          fontSize: reportBodySize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: reportInk),
      LayoutStyle.small => pw.TextStyle(
          fontSize: reportSmallSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: reportMuted),
    };

/// Every image name a document references, so a caller can fetch them
/// from the library before rendering — the same contract as the bands'
/// `reportImageRefs`.
Set<String> layoutImageNames(LayoutDocument document) {
  final names = <String>{};
  void walk(List<LayoutElement> elements) {
    for (final el in elements) {
      switch (el) {
        case LayoutImage(:final name):
          names.add(name);
        case LayoutBox(:final children):
          walk(children);
        case LayoutColumns(:final columns):
          columns.forEach(walk);
        case LayoutText() ||
              LayoutRule() ||
              LayoutSpacer() ||
              LayoutTable() ||
              LayoutMarkup():
          break;
      }
    }
  }

  for (final zone in [
    document.header,
    document.continuation,
    document.body,
    document.footer,
  ]) {
    walk(zone.children);
  }
  return names;
}

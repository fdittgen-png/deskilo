// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every word a PDF prints is composed to Unicode NFC first, and a character
// its fonts still cannot draw is reported, never dropped silently.
//
// A name typed decomposed ("Zoe" + U+0308, as some keyboards and imports
// write it) reached the PDF as two code points; the embedded fonts carry the
// precomposed "ë" but not the combining mark, so the pdf package drew "Zoe"
// and said nothing in a release build. Composed first, it prints "Zoë" with
// the same fonts. What still has no glyph (a Hebrew letter, say) is handed
// to [PdfGlyphGaps.onGap], once per document and code point, for the trace.
import 'package:deskilo_document_model/report_blocks.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Returns [text] composed to Unicode NFC, the form the fonts' precomposed
/// glyphs answer to. Every PDF widget passes its words through here, so a
/// decomposed "e" + U+0308 prints as the font's "ë" instead of a bare "e".
/// Text with nothing to compose comes back as the same instance.
String pdfText(String text) {
  for (final unit in text.codeUnits) {
    // Below U+0300 nothing composes and nothing is a combining mark.
    if (unit >= 0x0300) return unorm.nfc(text);
  }
  return text;
}

/// The characters the pdf package skips when it looks for a glyph: line
/// breaks, tabs and the spaces it lays out itself (pdf 3.12, `RichText`).
/// Copied rather than imported because the package keeps the set private;
/// without it every tab and line break would be reported as undrawable.
const Set<int> pdfLayoutSpaces = {
  0x0a, 0x09, 0x00A0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, //
  0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x202F, 0x205F, 0x3000,
};

/// Returns the code points of [text] that [drawable] rejects, each once, in
/// the order they first appear. One rule for both callers: the preview asks
/// it of the font files' character maps, [PdfText] of the fonts it lays out
/// with, so the warning and the trace never disagree.
List<int> undrawableRunes(String text, bool Function(int rune) drawable) {
  final gaps = <int>[];
  for (final rune in text.runes) {
    if (pdfLayoutSpaces.contains(rune) || gaps.contains(rune)) continue;
    if (!drawable(rune)) gaps.add(rune);
  }
  return gaps;
}

/// Returns the code points [drawable] rejects anywhere in [report], after
/// composing its words exactly as the PDF does (subheadings upper-cased
/// too). The quick preview uses it to name what the printed PDF will leave
/// out, before anyone prints.
List<int> reportGlyphGaps(
  RenderedReport report,
  bool Function(int rune) drawable,
) {
  final words = StringBuffer();
  void walk(List<ReportBlock> blocks) {
    for (final block in blocks) {
      switch (block) {
        case ReportHeading(:final text) ||
            ReportText(:final text) ||
            ReportMuted(:final text):
          words.writeln(pdfText(text));
        case ReportSubheading(:final text):
          words.writeln(pdfText(text.toUpperCase()));
        case ReportTableRow(:final cells):
          cells.map(pdfText).forEach(words.writeln);
        case ReportColumns(:final columns):
          columns.forEach(walk);
        case ReportDivider() || ReportSpacer() || ReportImage():
          break;
      }
    }
  }

  for (final band in [
    report.header,
    report.body,
    report.footer,
    report.continuation,
  ]) {
    walk(band);
  }
  return undrawableRunes(words.toString(), drawable);
}

/// Returns the conventional name of a code point ("U+05D0"), used in the
/// trace and the preview warning so both name a character the same way.
String codePointLabel(int rune) =>
    'U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}';

/// Where a PDF reports a character it could not draw. The package cannot
/// reach the app's trace, so the app plugs its sink in here at start-up;
/// [PdfText] is the only reporter.
abstract final class PdfGlyphGaps {
  /// Called once per document and code point. The app routes it to its
  /// trace (`installPdfGlyphGapTrace`); it receives the code point only,
  /// never the text around it, which may be a person's name. Null (tests,
  /// the command-line tools) skips the check entirely.
  static void Function(int rune)? onGap;

  // Keyed by the PdfDocument, so a long letter with the same missing letter
  // on every line logs it once, and the entry dies with the document.
  static final Expando<Set<int>> _reported = Expando('pdf glyph gaps');

  /// Passes [rune] to [onGap] unless [document] already reported it.
  static void _report(Object document, int rune) {
    final seen = _reported[document] ??= <int>{};
    if (seen.add(rune)) onGap?.call(rune);
  }
}

/// A `pw.Text` whose words are composed to NFC and which reports what its
/// fonts cannot draw. Every PDF in the app (both report engines, letters,
/// invoices, labels, badges, workspace reports) draws its words through this
/// widget; a lint keeps `pw.Text(` out of the PDF code so no path bypasses it.
/// It subclasses `pw.Text` instead of wrapping it so tables, flex children
/// and tests that look for a `pw.Text` keep working unchanged.
class PdfText extends pw.Text {
  PdfText(
    String text, {
    super.style,
    super.textAlign,
    super.textDirection,
    super.softWrap,
    super.tightBounds,
    super.textScaleFactor,
    super.maxLines,
    super.overflow,
  }) : super(pdfText(text));

  /// The same text, going on to the next page where a page ends inside it; only for a text that stands straight on the
  /// page.
  PdfText overPages() => PdfText((text as pw.TextSpan).text ?? '',
      style: text.style, textAlign: textAlign, textDirection: textDirection, softWrap: softWrap,
      textScaleFactor: textScaleFactor, maxLines: maxLines, overflow: pw.TextOverflow.span);

  /// Reports this text's undrawable characters, then lays it out exactly as
  /// `pw.Text` does. The check runs at layout because only then are the
  /// theme, and so the font actually used, known.
  @override
  void layout(
    pw.Context context,
    pw.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    _reportGaps(context);
    super.layout(context, constraints, parentUsesSize: parentUsesSize);
  }

  /// Asks, span by span, the font the pdf package will pick (the span's style
  /// merged over the theme's, then its fallbacks) the same question it asks
  /// before drawing. Calling getFont first does not change the PDF: the
  /// package caches the font per document and asks for it right after, which
  /// a test pins by comparing the bytes with and without a sink.
  void _reportGaps(pw.Context context) {
    if (PdfGlyphGaps.onGap == null) return;
    text.visitChildren(
      (span, style, annotation) {
        final words = span is pw.TextSpan ? span.text : null;
        final font = style?.font;
        if (words == null || font == null) return true;
        final pdfFont = font.getFont(context);
        final fallback = [
          for (final f in style!.fontFallback) f.getFont(context),
        ];
        for (final rune in undrawableRunes(
          words,
          (rune) =>
              pdfFont.isRuneSupported(rune) ||
              fallback.any((f) => f.isRuneSupported(rune)),
        )) {
          PdfGlyphGaps._report(context.document, rune);
        }
        return true;
      },
      pw.Theme.of(context).defaultTextStyle,
      null,
    );
  }
}

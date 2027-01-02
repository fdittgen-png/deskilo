// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4160 -- the generic report blocks and the rendered bands, in the neutral
// document model. They were parsed first in the invoice engine (#470), but a
// band's text is not invoice data and a workspace report draws the same
// blocks. A rendered text maps line-by-line onto blocks through a small
// markup:
//
//   `# text`   → document title        `## text` → section heading
//   `> text`   → small muted text      `---`     → accent divider
//   `a | b`    → table row, cells after the first right-aligned
//   `= a | b`  → bold table row (headers, totals); so is `**a** | **b**`
//   `**text**` → never printed as markers (#4861): dropped elsewhere
//   blank line → vertical spacing      anything else → body text
//   `![name]` → an image from the workspace's report-image library
//   (#488) — the logo, a stamp, a signature scan; unresolved names
//   render as nothing. `![name|size|align]` (#822) sizes it S/M/L and
//   aligns it left/center/right; a bare `![name]` stays medium, left.
//   XL (#2898) is a picture the page is about — a level's plan.
//   `:::` … `|||` … `:::` → side-by-side columns (#482): the fenced
//   region is split at `|||` into equal-width columns, each parsed with
//   the same markup. An empty first column pushes the second to the
//   right — the classic seller-left/client-right address row and the
//   right-aligned totals block of a French facture.
//
// A value filled into a template is guarded first (markup_guard.dart): it is
// never read as markup, and is opened again when a block stores its text.
//
// No template language, tracing, report-kind registry or application type is
// here: the host expands its own template and hands over the rendered text, or
// the finished bands.
import 'markup_guard.dart';
import 'paper.dart';

/// One renderable block of a band.
sealed class ReportBlock {
  const ReportBlock();
}

class ReportHeading extends ReportBlock {
  const ReportHeading(this.text);
  final String text;
}

class ReportSubheading extends ReportBlock {
  const ReportSubheading(this.text);
  final String text;
}

class ReportText extends ReportBlock {
  const ReportText(this.text);
  final String text;
}

class ReportMuted extends ReportBlock {
  const ReportMuted(this.text);
  final String text;
}

class ReportDivider extends ReportBlock {
  const ReportDivider();
}

class ReportSpacer extends ReportBlock {
  const ReportSpacer();
}

class ReportTableRow extends ReportBlock {
  const ReportTableRow(this.cells, {this.bold = false});
  final List<String> cells;
  final bool bold;
}

/// An image reference (#488): `![name]` names a file in the workspace's
/// report-image library. The renderers resolve it to bytes; an unknown
/// name renders as nothing — a template must never break on a deleted
/// image.
class ReportImage extends ReportBlock {
  const ReportImage(
    this.name, {
    this.size = ReportImageSize.medium,
    this.align = ReportImageAlign.left,
  });

  /// `![name|size|align]` (#822) — the size and alignment are optional
  /// and order-free after the name; unknown words are ignored.
  factory ReportImage.parse(String inner) {
    final parts = inner.split('|').map((p) => p.trim()).toList();
    var size = ReportImageSize.medium;
    var align = ReportImageAlign.left;
    for (final part in parts.skip(1)) {
      size = ReportImageSize.values
              .where((v) => v.code == part.toLowerCase())
              .firstOrNull ??
          size;
      align = ReportImageAlign.values
              .where((v) => v.name == part.toLowerCase())
              .firstOrNull ??
          align;
    }
    return ReportImage(openMarkup(parts.first), size: size, align: align);
  }

  final String name;
  final ReportImageSize size;
  final ReportImageAlign align;

  /// The inner markup (`name|size|align`), the defaults left out so a
  /// plain `![logo]` round-trips as itself.
  String get markup => [
        name,
        if (size != ReportImageSize.medium) size.code,
        if (align != ReportImageAlign.left) align.name,
      ].join('|');
}

/// The image sizes a band can ask for (#822) — heights in points.
enum ReportImageSize {
  small('s', 40),
  medium('m', 64),
  large('l', 96),

  /// #2898 — a picture the page is about, at the height the data report
  /// prints a level's plan; a wide one is held to the page width.
  extraLarge('xl', 300);

  const ReportImageSize(this.code, this.height);
  final String code;
  final double height;
}

/// Where an image sits on its line (#822).
enum ReportImageAlign { left, center, right }

/// Side-by-side columns (#482) — each an independently parsed block
/// list, rendered equal-width. Nesting is not supported: an inner `:::`
/// simply closes the group.
class ReportColumns extends ReportBlock {
  const ReportColumns(this.columns);
  final List<List<ReportBlock>> columns;
}

/// The rendered bands of one document: what a host hands the PDF renderer
/// after it has expanded its template, whatever the document is (an invoice, a
/// letter, a workspace report).
class RenderedReport {
  const RenderedReport({
    required this.header,
    required this.body,
    required this.footer,
    this.continuation = const [],
    this.numberFirstPage = false,
    this.paper = Paper.a4,
    this.behind,
  });

  final List<ReportBlock> header;
  final List<ReportBlock> body;
  final List<ReportBlock> footer;

  /// #872 — the header pages 2+ carry instead of the letterhead. Empty
  /// means the document draws its built-in identification strip.
  final List<ReportBlock> continuation;

  /// #2862 — whether page 1 carries its number too: a report's pages are
  /// counted from the first, a letter's from the second. The host decides
  /// (per document kind) and passes the answer.
  final bool numberFirstPage;

  /// #3852 — the paper the report is printed on.
  final Paper paper;

  /// Makes the same document from the design that stands behind this one, for
  /// a page that has no room for this one; null when nothing stands behind it.
  final RenderedReport Function()? behind;

  /// This report with [behind] for the document that stands behind it.
  RenderedReport backedBy(RenderedReport Function() behind) =>
      _with(numberFirstPage: numberFirstPage, paper: paper, behind: behind);

  /// This report with page 1 numbered or not, as the host resolved it.
  RenderedReport withNumberFirstPage(bool numbered) =>
      numbered == numberFirstPage
      ? this
      : _with(numberFirstPage: numbered, paper: paper);

  /// #3852 — this report printed on [on]; null keeps its own paper.
  RenderedReport onPaper(Paper? on) => on == null || on == paper
      ? this
      : _with(numberFirstPage: numberFirstPage, paper: on);

  /// A copy with these page settings; [behind] is kept unless it is given.
  RenderedReport _with({
    required bool numberFirstPage,
    required Paper paper,
    RenderedReport Function()? behind,
  }) =>
      RenderedReport(
        header: header,
        body: body,
        footer: footer,
        continuation: continuation,
        numberFirstPage: numberFirstPage,
        paper: paper,
        behind: behind ?? this.behind,
      );
}

/// Every image name a rendered report references (#488), the strip of
/// the pages after the first included — what the
/// PDF builders must resolve to bytes before rendering.
Set<String> reportImageRefs(RenderedReport report) {
  final refs = <String>{};
  void walk(List<ReportBlock> blocks) {
    for (final block in blocks) {
      if (block is ReportImage) refs.add(block.name);
      if (block is ReportColumns) block.columns.forEach(walk);
    }
  }

  walk(report.header);
  walk(report.body);
  walk(report.footer);
  walk(report.continuation);
  return refs;
}

/// Line-by-line markup → blocks; see the header comment for the rules.
List<ReportBlock> parseReportMarkup(String rendered) =>
    _parseLines([for (final line in rendered.split('\n')) ..._linesOf(line)]);

/// The lines a [line] of a filled template stands for: the line breaks of a guarded value divide it, but not in a row,
/// where the lines of a value stay together in their cell.
List<String> _linesOf(String line) =>
    line.contains(guardedLineBreak) && !line.contains('|') ? line.split(guardedLineBreak) : [line];

List<ReportBlock> _parseLines(List<String> lines) {
  final blocks = <ReportBlock>[];
  var pendingSpace = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trimRight();
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      // Collapse runs of blank lines into ONE spacer, and never lead
      // with one.
      pendingSpace = blocks.isNotEmpty;
      continue;
    }
    // A heading, a total, a bold or a small-print line whose field was empty arrives as a bare marker: no line, and the
    // space around it stays one.
    if (const {'#', '##', '>', '=', '****'}.contains(trimmed)) continue;
    if (pendingSpace) {
      blocks.add(const ReportSpacer());
      pendingSpace = false;
    }
    if (trimmed == ':::') {
      // Column group (#482): collect to the closing fence, split at
      // `|||`, parse each column with the same rules.
      final columns = <List<String>>[[]];
      var j = i + 1;
      for (; j < lines.length && lines[j].trim() != ':::'; j++) {
        if (lines[j].trim() == '|||') {
          columns.add([]);
        } else {
          columns.last.add(lines[j]);
        }
      }
      i = j;
      blocks.add(ReportColumns(
        [for (final column in columns) _parseLines(column)],
      ));
      continue;
    }
    if (trimmed.startsWith('![') && trimmed.endsWith(']')) {
      blocks.add(ReportImage.parse(
          trimmed.substring(2, trimmed.length - 1).trim()));
      continue;
    }
    blocks.add(_lineBlock(trimmed));
  }
  return blocks;
}

/// One line of markup that is neither a column group nor an image: a divider, a heading, a muted line, a table row or text.
ReportBlock _lineBlock(String trimmed) {
  if (trimmed == '---') return const ReportDivider();
  // a heading of a lower order is set as a section too: its marks are never printed
  if (trimmed.startsWith('### ')) return ReportSubheading(_plain(trimmed.substring(4).trim()));
  if (trimmed.startsWith('## ')) return ReportSubheading(_plain(trimmed.substring(3).trim()));
  if (trimmed.startsWith('# ')) return ReportHeading(_plain(trimmed.substring(2).trim()));
  if (trimmed.startsWith('> ')) return ReportMuted(_plain(trimmed.substring(2).trim()));
  if (!trimmed.contains('|')) return ReportText(_plain(trimmed));
  final marked = trimmed.startsWith('= ');
  final cells = [for (final cell in (marked ? trimmed.substring(2) : trimmed).split('|')) cell.trim()];
  final filled = cells.where((c) => c.isNotEmpty);
  return ReportTableRow(
    [for (final cell in cells) _plain(cell)],
    bold: marked || filled.isNotEmpty && filled.every(_strong),
  );
}

/// #4861 -- `**text**`, the bold a person writes in a band, is never printed as such: a table row whose every filled cell is
/// wrapped in it is a bold row (`= a | b`), and the markers are dropped from whatever else carries them. The two stars of
/// a guarded value are text and stay.
bool _strong(String cell) => cell.length > 4 && cell.startsWith('**') && cell.endsWith('**');

/// The words of a block: without the bold markers of the designer, with every guarded value opened.
String _plain(String text) => openMarkup(text.contains('**') ? text.replaceAll('**', '') : text);

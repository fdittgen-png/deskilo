// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page can hold.
//
// The PDF library lays the elements of a body out one below the other and opens a new page when one does not fit. An
// element taller than every page breaks that: at best the library refuses it, at worst it opens pages for ever, and its
// own limit is an assertion that a released app does not have. So the body goes through here first: whatever a page
// holds stays exactly as it is, a taller element is handed over in parts, and one that has no parts is refused with its
// place in the design.
import 'dart:math' as math;

import 'package:deskilo_document_model/layout_units.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_text.dart';

/// Below this many points between the strip of page 2 and the footer no line of text fits.
const _leastRoom = 20.0;

/// The library's own limit, which only a test or a debug run knows, out of the way of [PageFlow.turn].
const endlessPages = 1 << 30;

/// The space between two columns.
const _columnGap = 16.0;

/// Each widget's own part of its place in the design ("table[2]"), for the message of a refusal.
final _segments = Expando<String>('place in the design');

/// [widget], which the design calls [segment] at its place.
W placedAt<W extends pw.Widget>(String segment, W widget) {
  _segments[widget] = segment;
  return widget;
}

/// Side-by-side columns of equal width, top-aligned, with a gap before each but the first.
class PageColumns extends pw.StatelessWidget {
  PageColumns(this.columns);

  final List<List<pw.Widget>> columns;

  /// The columns while a page holds them; taller ones [PageFlow] divides.
  @override
  pw.Widget build(pw.Context context) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (i, column) in columns.indexed)
            pw.Expanded(
              child: pw.Padding(
                padding: pw.EdgeInsets.only(left: i == 0 ? 0 : _columnGap),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: column,
                ),
              ),
            ),
        ],
      );
}

/// Something that stands as [whole] where a page holds it, and otherwise as [parts], one below the other.
class WholeOrParts extends pw.StatelessWidget {
  WholeOrParts({required this.whole, required this.parts});

  final pw.Widget whole;
  final List<pw.Widget> parts;

  /// The arrangement a page holds.
  @override
  pw.Widget build(pw.Context context) => whole;
}

/// The pages of one flowing body, [width] by [height] points between their margins.
class PageFlow {
  PageFlow({required this.width, required this.height});

  /// The flow on the pages of [theme].
  factory PageFlow.on(pw.PageTheme theme) {
    final margin = theme.margin!.resolve(theme.textDirection ?? pw.TextDirection.ltr);
    return PageFlow(
      width: theme.pageFormat.width - margin.horizontal,
      height: theme.pageFormat.height - margin.vertical,
    );
  }

  final double width, height;

  /// What is free for the body on each page after the first.
  double _room = double.infinity;

  /// The pages this body can need at most, and the number of its first one.
  double _most = double.infinity;
  int? _first;

  /// Called for every new page, from the header of the document. A body that has taken more pages than its content can
  /// fill has no end: it is refused, in a released app too.
  void turn(pw.Context context) {
    final first = _first ??= context.pageNumber;
    if (context.pageNumber - first >= _most) {
      throw LayoutException(LayoutError.tooTall, 'body has no end after ${_most.floor()} pages',
          place: 'report-layout/body');
    }
  }

  /// [body] so that each of its widgets either fits a page or goes on to the next one. [head] is the strip of the pages
  /// after the first, [foot] the footer. An empty body still gets its page.
  List<pw.Widget> fit(
    pw.Context context,
    List<pw.Widget> body, {
    List<pw.Widget> head = const [],
    List<pw.Widget> foot = const [],
  }) {
    final above = _heightOf(context, head), below = _heightOf(context, foot);
    // a hair less, so that what fills a page to its end is not one rounding error too tall for it
    _room = height - above - below - 0.01;
    if (_room < _leastRoom) throw _tooTall(below > above ? 'footer' : 'continuation');
    final fitting = [for (final widget in body) ..._fitted(context, widget, width, 'body', onPage: true)];
    _most = 20 + fitting.fold(0, (sum, widget) => sum + _weightOf(widget));
    // without a widget the library opens no page at all, and the letterhead and the footer would be lost with it
    return fitting.isEmpty ? [pw.SizedBox()] : fitting;
  }

  /// The height [widgets] take below each other.
  double _heightOf(pw.Context context, List<pw.Widget> widgets) => widgets.fold(0, (sum, widget) {
        widget.layout(context, pw.BoxConstraints(maxWidth: width));
        return sum + (widget.box?.height ?? 0);
      });

  /// [widget] itself where a page holds it at [width], and otherwise its parts.
  List<pw.Widget> _fitted(pw.Context context, pw.Widget widget, double width, String place, {required bool onPage}) {
    widget.layout(context, pw.BoxConstraints(maxWidth: width));
    if (!_isTooTall(widget)) return [widget];
    final segment = _segments[widget];
    return _parts(context, widget, width, segment == null ? place : '$place/$segment', onPage: onPage);
  }

  /// Whether no page holds [widget], as it was laid out last.
  bool _isTooTall(pw.Widget widget) => (widget.box?.height ?? 0) > _room;

  /// The parts of [widget], which is taller than a page. Only what stands straight [onPage] goes on to the next one by
  /// itself; inside a column everything is one piece.
  List<pw.Widget> _parts(pw.Context context, pw.Widget widget, double width, String place, {required bool onPage}) {
    List<pw.Widget> fitted(Iterable<pw.Widget> widgets, [double? inside]) =>
        [for (final w in widgets) ..._fitted(context, w, inside ?? width, place, onPage: onPage)];
    switch (widget) {
      case pw.SizedBox(width: final own, height: final h?, :final child) when h > _room:
        return [pw.SizedBox(width: own, height: _room, child: child)];
      case pw.SizedBox(width: final own?, height: null, :final child?):
        final inside = math.min(own, width);
        return [for (final part in fitted([child], inside)) pw.SizedBox(width: inside, child: part)];
      case pw.Image():
        return [pw.ConstrainedBox(constraints: pw.BoxConstraints(maxHeight: _room), child: widget)];
      case WholeOrParts(:final parts):
        return fitted(parts);
      case PdfText() when onPage:
        return [widget.overPages()];
      case PageColumns(:final columns) when onPage:
        return [_divided(context, columns, width, place)];
      case pw.Column(:final children):
        // the library ends a page between the children, as long as each fits one
        if (onPage && !children.any(_isTooTall)) return [widget];
        final stretched = widget.crossAxisAlignment == pw.CrossAxisAlignment.stretch;
        return [
          for (final part in fitted(children))
            stretched && !_takesWidth(part) ? pw.SizedBox(width: width, child: part) : part,
        ];
      case pw.Table(:final children):
        for (final (i, row) in children.indexed) {
          if (row.children.any(_isTooTall)) throw _tooTall('$place/row[${i + 1}]');
        }
        if (onPage) return [widget];
        return [for (final row in children) pw.Table(columnWidths: widget.columnWidths, children: [row])];
      // a frame around something that divides itself
      case final pw.SpanningWidget spanning when onPage && spanning.canSpan:
        return [widget];
      default:
        throw _tooTall(place);
    }
  }

  /// [columns] that each go on to the next page by themselves, at the places [PageColumns] gives them.
  pw.Widget _divided(pw.Context context, List<List<pw.Widget>> columns, double width, String place) => pw.Partitions(
        children: [
          for (final (i, column) in columns.indexed)
            pw.Partition(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final widget in column)
                    for (final part in _fitted(
                        context, widget, width / columns.length - (i == 0 ? 0 : _columnGap), '$place/column[${i + 1}]',
                        onPage: false))
                      pw.Padding(padding: pw.EdgeInsets.only(left: i == 0 ? 0 : _columnGap), child: part),
                ],
              ),
            ),
        ],
      );

  /// Whether [widget] is as wide as its place without being told, or stands the same at any width.
  bool _takesWidth(pw.Widget widget) =>
      widget is PdfText || widget is pw.Table || widget is pw.Partitions || widget is PageColumns;

  /// How many pages [widget] can ask for at the very most: one for each thing in it, and one for a thousand letters.
  double _weightOf(pw.Widget? widget) => switch (widget) {
        null => 0,
        pw.RichText(:final text) => 1 + text.toPlainText().length / 1000,
        PageColumns(:final columns) => _weightOfAll(columns.expand((c) => c)),
        pw.Partitions(:final children) => _weightOfAll(children.map((p) => p.child)),
        pw.Table(:final children) => children.fold(1, (sum, row) => sum + 1 + _weightOfAll(row.children)),
        pw.MultiChildWidget(:final children) => _weightOfAll(children),
        pw.SizedBox(:final child) || pw.SingleChildWidget(:final child) => 1 + _weightOf(child),
        _ => 1,
      };

  /// The [_weightOf] of all [widgets] and the one that holds them.
  double _weightOfAll(Iterable<pw.Widget> widgets) => widgets.fold(1, (sum, widget) => sum + _weightOf(widget));

  /// The refusal of the element at [place].
  LayoutException _tooTall(String place) => LayoutException(LayoutError.tooTall, '$place is taller than a page', place: place);
}

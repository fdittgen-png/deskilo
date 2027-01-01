// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a records table shares its width: it measures what it shows. A number,
// a date, a document's number and a state are as wide as the longest value
// loaded, in the style, the text size and the language they are painted in:
// they are never broken and never cut. Words give way first, down to a least
// width; then whole columns go, by the rank their list gives them; and where
// even those that stay to the last do not fit, [RecordFit.fits] says so and
// the rows are drawn as cards.
//
// Measuring is cheap for a long list: only strings are measured, never a row
// laid out. The digits of figures are equally wide, so an amount is measured
// by its shape ("€0,000.00") and ten thousand amounts come down to a dozen
// texts; a text is measured once per style; and nothing is read again while
// the rows, the columns and the way they are painted stay the same.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../adaptive/window_class.dart';
import 'kit_metrics.dart';
import 'list_detail_open.dart';
import 'records_table_model.dart';
import 'status_chip.dart';

/// The widths of one column, its side gaps included: under [floor] a heading breaks inside a word; under [least] the
/// column goes rather than shrink further; at [whole] nothing of it is cut. A value that is read whole has one width.
typedef RecordWidth = ({double floor, double least, double whole});

/// The columns of [columns] that fit [available] wide, given each one's
/// narrowest width [least] (by id): while they do not, one goes, the highest
/// [RecordColumn.rank] first and among equals the right-most; one of rank 0
/// and one that may not be hidden stay, and so does one of those the table
/// cannot read ([unread], by id) that its list gives no rank: it may hold
/// what a person acts with. The order is kept.
List<RecordColumn<T>> columnsFitting<T>(
  List<RecordColumn<T>> columns,
  Map<String, double> least,
  double available, {
  Set<String> unread = const {},
}) {
  final kept = [...columns];
  double need() => kept.fold(0.0, (sum, c) => sum + (least[c.id] ?? 0));
  while (need() > available) {
    RecordColumn<T>? drop;
    for (final c in kept) {
      if (!c.hideable || c.rank == 0 || (c.rank == null && unread.contains(c.id))) continue;
      if (drop == null || _leaves(c) >= _leaves(drop)) drop = c;
    }
    if (drop == null) break;
    kept.remove(drop);
  }
  return kept;
}

/// How early [c] goes: the rank its list gives it; without one, a column of a wider window
/// first ([RecordColumn.shownFrom]), and in each window words before what is read whole.
int _leaves<T>(RecordColumn<T> c) =>
    c.rank ?? 2 * c.shownFrom.index + (c.kind.readWhole && c.kind != RecordColumnKind.date ? 1 : 2);

/// The width of each of [columns] in [available], given what each needs ([of], by id). With room for everything they
/// share it by flex, none under what it needs whole. With less, each keeps its least width and what is over goes where
/// something is still cut. The sum is [available].
List<double> recordColumnWidths<T>(List<RecordColumn<T>> columns, Map<String, RecordWidth> of, double available) {
  final needs = [for (final c in columns) of[c.id] ?? (floor: 0.0, least: 0.0, whole: 0.0)];
  double sum(double Function(RecordWidth w) one) => needs.fold(0.0, (total, w) => total + one(w));

  /// From [low] towards [high], each by the same part of what it lacks.
  List<double> between(double Function(RecordWidth w) low, double Function(RecordWidth w) high) {
    final lack = sum(high) - sum(low);
    final part = lack <= 0 ? 0.0 : ((available - sum(low)) / lack).clamp(0.0, 1.0);
    return [for (final w in needs) low(w) + part * (high(w) - low(w))];
  }

  if (sum((w) => w.whole) <= available) {
    return _byFlex([for (final c in columns) c.flex], [for (final w in needs) w.whole], available);
  }
  if (sum((w) => w.least) <= available) return between((w) => w.least, (w) => w.whole);
  if (sum((w) => w.floor) <= available) return between((w) => w.floor, (w) => w.least);
  // Nothing more can go: every column gives the same part, so that the row never runs past its window.
  final part = available / sum((w) => w.floor);
  return [for (final w in needs) w.floor * part];
}

/// [available] shared by [flex]; a share under its [needs] is raised to it, and the others share the rest.
List<double> _byFlex(List<int> flex, List<double> needs, double available) {
  final raised = <int>{};
  while (true) {
    var shares = 0;
    var room = available;
    for (final (i, f) in flex.indexed) {
      raised.contains(i) ? room -= needs[i] : shares += f;
    }
    double widthOf(int i) => raised.contains(i) ? needs[i] : room * flex[i] / shares;
    final short = [
      for (var i = 0; i < flex.length; i++)
        if (!raised.contains(i) && widthOf(i) < needs[i] - 0.01) i,
    ];
    if (short.isEmpty) return [for (var i = 0; i < flex.length; i++) widthOf(i)];
    raised.addAll(short);
  }
}

/// What a table draws of its columns, and how wide.
@immutable
class RecordFit<T> {
  const RecordFit._({
    required this.columns,
    required this.widths,
    required this.left,
    required this.fits,
    required this._ruler,
  });

  /// The columns drawn, in their order, and the width of each with its side gaps.
  final List<RecordColumn<T>> columns;
  final List<double> widths;

  /// The columns the person did not hide and the table has no room for: a row still says them in its menu.
  final List<RecordColumn<T>> left;

  /// Whether the columns that stay to the last have the room their headings and figures need; otherwise a row reads
  /// better as a card.
  final bool fits;
  final RecordRuler<T> _ruler;

  /// Whether [cell], in the column at [index], is cut there.
  bool cuts(int index, Widget cell) {
    final kind = columns[index].kind;
    if (kind.readWhole && kind != RecordColumnKind.number) return false;
    final wide = _ruler._cell(cell, kind)?.whole ?? 0;
    final lines = cell is Text ? cell.maxLines ?? 1 : 1;
    return wide > lines * (widths[index] - 2 * AppSpacing.sm) + 0.5;
  }

  /// Whether the table reads all of [cell]: no part of it draws itself, so its words say what it shows.
  bool reads(Widget cell) => _ruler._cell(cell, RecordColumnKind.text)?.read ?? false;

  /// Whether [cell] shows nothing at all, so that nothing is said of its column.
  bool isBlank(Widget cell) => _ruler._cell(cell, RecordColumnKind.text)?.whole == 0;
}

/// What [cell] says, as words: those of a text, a pill and a sign that has a name, of each part of a row or a column
/// the table can read. Null where it reads none. A picture in a box of a fixed size says nothing.
String? recordWords(Widget cell) => switch (cell) {
  Text(:final data?) => data,
  StatusChip(:final label) => label,
  Icon(:final semanticLabel) => semanticLabel ?? '',
  SizedBox(:final width, :final child) => child == null ? '' : recordWords(child) ?? (width == null ? null : ''),
  Align(:final child?) ||
  KeyedSubtree(:final child) ||
  Semantics(:final child?) ||
  Tooltip(:final child?) ||
  Flexible(:final child) => recordWords(child),
  Row(:final children) || Column(:final children) || Wrap(:final children) => _joined(children),
  _ => null,
};

/// The words of those of [parts] that can be read; null when some draw themselves and the others say nothing.
String? _joined(List<Widget> parts) {
  final said = [for (final part in parts) recordWords(part)];
  final words = said.nonNulls.where((w) => w.isNotEmpty).join(' · ');
  return words.isEmpty && said.contains(null) ? null : words;
}

/// How wide a cell is on one line: [least] with its words cut as short as they go, [whole] with nothing cut. [read]:
/// every part of it was measured, and none draws itself.
typedef _Span = ({double least, double whole, bool read});

/// How everything a table shows is painted; a text is as wide as it was while this is the same.
typedef _Hand = ({
  TextStyle body,
  TextStyle heading,
  TextStyle pill,
  TextScaler scaler,
  TextDirection direction,
  Locale? locale,
  bool bold,
  double? letters,
  double? words,
});

/// Measures the columns of one table and keeps what it measured.
class RecordRuler<T> {
  _Hand? _hand;
  List<RecordColumn<T>>? _columns;
  List<T>? _rows;
  final _needs = <String, RecordWidth>{};

  /// The columns with a cell that draws itself, by id.
  final _unread = <String>{};
  final _texts = <(String, TextStyle), double>{};
  final _digits = <TextStyle, String>{};

  /// How many texts are kept before the ruler starts over: a list read page after page does not keep every one.
  static const int _kept = 4000;

  /// What a table of [columns] draws in [width], of which its ticks and actions take [taken]: the columns the person
  /// left ([hidden]), those that stay beside a record that is open, and of these the ones that fit the longest values of
  /// [rows], every row loaded, so that a filter moves no column.
  RecordFit<T> fit(
    BuildContext context, {
    required List<RecordColumn<T>> columns,
    required List<T> rows,
    required double width,
    double taken = 0,
    Set<String> hidden = const {},
  }) {
    _holdAs(context, columns, rows);
    final available = math.max(0.0, width - 2 * AppSpacing.md - taken);
    final wanted = columnsShown(columns, hidden, beside: ListDetailOpen.of(context), room: WindowClass.ofWidth(width));
    final needs = {for (final c in wanted) c.id: _needs[c.id] ??= _need(context, c, rows)};
    // one that stays because it cannot be read makes itself narrow before a figure goes
    final least = {
      for (final c in wanted)
        c.id: c.rank == null && _unread.contains(c.id) ? needs[c.id]!.floor : needs[c.id]!.least,
    };
    final kept = columnsFitting(wanted, least, available, unread: _unread);
    return RecordFit._(
      columns: kept,
      widths: recordColumnWidths(kept, needs, available),
      left: [
        for (final c in columnsShown(columns, hidden, beside: false))
          if (!kept.contains(c)) c,
      ],
      fits: kept.fold(0.0, (sum, c) => sum + needs[c.id]!.floor) <= available,
      ruler: this,
    );
  }

  /// Forgets what was measured for other rows, other columns or another way of painting them.
  void _holdAs(BuildContext context, List<RecordColumn<T>> columns, List<T> rows) {
    final theme = Theme.of(context);
    final hand = (
      body: theme.textTheme.bodyMedium ?? const TextStyle(),
      heading: theme.textTheme.labelSmall ?? const TextStyle(),
      pill: StatusChip.styleIn(theme) ?? const TextStyle(),
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
      bold: MediaQuery.boldTextOf(context),
      letters: MediaQuery.maybeLetterSpacingOverrideOf(context),
      words: MediaQuery.maybeWordSpacingOverrideOf(context),
    );
    if (hand == _hand && identical(columns, _columns) && identical(rows, _rows)) return;
    if (hand != _hand || _texts.length > _kept) {
      _texts.clear();
      _digits.clear();
    }
    _hand = hand;
    _columns = columns;
    _rows = rows;
    _needs.clear();
    _unread.clear();
  }

  /// The widths of [c] over [rows].
  RecordWidth _need(BuildContext context, RecordColumn<T> c, List<T> rows) {
    const gaps = 2 * AppSpacing.sm;
    final arrow = c.sortKey == null ? 0.0 : RecordHeadMetrics.sortRoom;
    final label = c.label.toUpperCase();
    final heading = _hand!.heading;
    final word = label.split(RegExp(r'\s+')).fold(0.0, (widest, w) => math.max(widest, _text(w, heading))) + arrow;
    final floor = gaps + word;
    final head = gaps + _text(label, heading) + arrow;
    final kind = c.kind;
    if (kind.readWhole) {
      final longest = _longestFigure(context, c, rows, kind);
      final value = math.max(floor, gaps + longest.least);
      return (floor: value, least: value, whole: math.max(math.max(value, head), gaps + longest.whole));
    }
    final longest = _longestWords(context, c, rows);
    return (floor: floor, least: math.max(floor, gaps + longest.least), whole: math.max(head, gaps + longest.whole));
  }

  /// How wide the longest value of [c] is, a column whose [kind] is read whole.
  _Span _longestFigure(BuildContext context, RecordColumn<T> c, List<T> rows, RecordColumnKind kind) {
    final enough = _hand!.scaler.scale(KitMetrics.recordTextWhole);
    var longest = _nothing;
    for (final r in rows) {
      final wide = _cell(c.cell(context, r), kind);
      // A cell the table cannot measure needs a kind that promises nothing.
      assert(
        (wide?.read ?? false) || c.kind == RecordColumnKind.text,
        'The ${c.kind.name} column "${c.id}" draws a cell the table cannot measure: give it a Text, a StatusChip, or a '
        'row or a column of these.',
      );
      longest = _wider(longest, _measured(c, wide));
    }
    return _upTo(enough, longest);
  }

  /// How wide the longest words of [c] are, up to [KitMetrics.recordTextWhole]: no more is asked for one long name.
  /// Only texts about as long as the longest so far are measured.
  _Span _longestWords(BuildContext context, RecordColumn<T> c, List<T> rows) {
    final enough = _hand!.scaler.scale(KitMetrics.recordTextWhole);
    var longest = _nothing;
    var letters = 0;
    for (final r in rows) {
      final cell = c.cell(context, r);
      if (cell case Text(data: final text?)) {
        if (longest.whole >= enough || text.length < letters * _shorter) continue;
        letters = math.max(letters, text.length);
      }
      longest = _wider(longest, _measured(c, _cell(cell, RecordColumnKind.text)));
    }
    return _upTo(enough, longest);
  }

  static _Span _upTo(double enough, _Span wide) =>
      (least: wide.least, whole: math.max(wide.least, math.min(wide.whole, enough)), read: wide.read);

  /// The width asked for a cell of [c] that is [wide], as far as it was measured.
  _Span _measured(RecordColumn<T> c, _Span? wide) => switch (wide) {
    null => _drawsItself(c),
    _Span(read: true) => wide,
    _ => _wider(wide, _drawsItself(c)),
  };

  /// A text of fewer letters than this part of the longest is not wider than it, for words of a language.
  static const double _shorter = 0.6;

  /// The width asked for a cell of [c] the table cannot measure: more, the greater the share its column asks for.
  _Span _drawsItself(RecordColumn<T> c) {
    _unread.add(c.id);
    final least = _hand!.scaler.scale(KitMetrics.recordTextLeast);
    return (least: least, whole: c.flex * least, read: false);
  }

  static const _Span _nothing = (least: 0, whole: 0, read: true);
  static _Span _whole(double width) => (least: width, whole: width, read: true);
  static _Span _wider(_Span a, _Span b) =>
      (least: math.max(a.least, b.least), whole: math.max(a.whole, b.whole), read: a.read && b.read);
  static _Span _beside(_Span a, _Span b) => (least: a.least + b.least, whole: a.whole + b.whole, read: a.read && b.read);

  /// How wide [cell] is drawn, null where it draws itself and the table cannot tell. Words give way, alone and as the
  /// flexible part of a row, also those that stand where a number is missing ("not shared with you"); a pill, an icon
  /// and every value of a [kind] that is read whole do not.
  _Span? _cell(Widget cell, RecordColumnKind kind) => switch (cell) {
    Text(:final data?, :final style) => _words(
      _lines(data, _styleOf(style, kind), figures: kind.readWhole),
      kept: kind.readWhole && (kind != RecordColumnKind.number || _digit.hasMatch(data)),
    ),
    StatusChip(:final label) => _whole(_lines(label, _hand!.pill) + 2 * StatusChip.inset),
    Icon(:final size) => _whole(size ?? AppSpacing.xl),
    SizedBox(:final width, child: null) => _whole(width ?? 0),
    SizedBox(:final width?) => _whole(width),
    Align(:final child?) ||
    KeyedSubtree(:final child) ||
    Semantics(:final child?) ||
    Tooltip(:final child?) ||
    Flexible(:final child) => _cell(child, kind),
    Row(:final children, :final spacing) => _parts(
      [for (final part in children) _partOfRow(part, kind)],
      _beside,
      _whole(spacing * math.max(0, children.length - 1)),
    ),
    Column(:final children) ||
    Wrap(:final children) => _parts([for (final part in children) _cell(part, kind)], _wider, _nothing),
    _ => null,
  };

  /// A text [whole] wide; only one that is [kept] whole never gives way.
  _Span _words(double whole, {required bool kept}) =>
      (least: kept ? whole : math.min(whole, _hand!.scaler.scale(KitMetrics.recordTextLeast)), whole: whole, read: true);

  /// The width of [part] in a row: only a flexible one gives way.
  _Span? _partOfRow(Widget part, RecordColumnKind kind) {
    final wide = _cell(part, kind);
    return part is Flexible || wide == null ? wide : (least: wide.whole, whole: wide.whole, read: wide.read);
  }

  /// [parts] put together by [join] from [first] on. One that draws itself counts as a control, so that what is cut beside
  /// it is still known to be; null when none can be measured.
  _Span? _parts(List<_Span?> parts, _Span Function(_Span a, _Span b) join, _Span first) =>
      parts.isNotEmpty && parts.every((part) => part == null)
      ? null
      : parts.fold(first, (all, part) => join(all!, part ?? _control));

  /// A part that draws itself: a control of the list, as wide as the least a finger hits.
  static const _Span _control = (least: KitMetrics.minTarget, whole: KitMetrics.minTarget, read: false);

  /// The style a cell's text of [own] style is painted in.
  TextStyle _styleOf(TextStyle? own, RecordColumnKind kind) {
    if (own != null && !own.inherit) return own;
    return _hand!.body.merge(recordFigures(kind)).merge(own);
  }

  /// The widest line of [text]; [figures]: all its digits are equally wide, so it is measured by its shape.
  double _lines(String text, TextStyle style, {bool figures = false}) {
    if (text.isEmpty) return 0;
    final shape = figures ? text.replaceAll(_digit, _digits[style] ??= _widestDigit(style)) : text;
    return shape.split('\n').fold(0.0, (widest, line) => math.max(widest, _text(line, style))) +
        // a pair of characters may stand a hair wider than the pair it was measured by
        (figures ? _hand!.scaler.scale(KitMetrics.recordFigureSlack) : 0);
  }

  static final RegExp _digit = RegExp(r'\d');

  /// The widest digit of [style]: any other makes a text of the same shape narrower, in a font without equal figures too.
  String _widestDigit(TextStyle style) {
    var widest = '0';
    for (var d = 1; d < 10; d++) {
      if (_text('$d', style) > _text(widest, style)) widest = '$d';
    }
    return widest;
  }

  double _text(String text, TextStyle style) => _texts[(text, style)] ??= _paint(text, style);

  double _paint(String text, TextStyle style) {
    final hand = _hand!;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          fontWeight: hand.bold ? FontWeight.bold : null,
          letterSpacing: hand.letters,
          wordSpacing: hand.words,
        ),
      ),
      textDirection: hand.direction,
      textScaler: hand.scaler,
      locale: hand.locale,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// What a value of [kind] adds to its text style: figures of one width where they stand in a column.
TextStyle? recordFigures(RecordColumnKind kind) => switch (kind) {
  RecordColumnKind.number ||
  RecordColumnKind.date ||
  RecordColumnKind.documentNumber => const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
  RecordColumnKind.text || RecordColumnKind.state => null,
};

/// The heading of a column that sorts.
abstract final class RecordHeadMetrics {
  /// The arrow that says which way the column is sorted.
  static const double arrow = AppSpacing.md;

  /// The room of the arrow and of the gap between it and the label.
  static const double sortRoom = arrow + AppSpacing.sm;
}

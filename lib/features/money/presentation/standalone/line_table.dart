// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a quote, an order or an invoice as a table: when there is room for it, how wide each column is, and the
// headings that stand once above the rows.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_metrics.dart';

/// The measures of the table, at the size the person reads in: a larger text needs wider columns and leaves room for fewer.
///
/// With room for it a line is one row, its controls at its end ([oneRow]); with less, as on a tablet, the controls stand under
/// the row, and with less again a line is a card.
class LineTable {
  const LineTable._(this._room, this._scale, {required this.numbered, required this.dated, required this.taxed});

  /// The table in [room] of width; [numbered] where the lines carry numbers, [dated] where the lines' days differ, [taxed]
  /// where they have a VAT rate.
  factory LineTable.of(BuildContext context, double room, {required bool numbered, required bool dated, required bool taxed}) =>
      LineTable._(room, MediaQuery.textScalerOf(context).scale(_probe) / _probe, numbered: numbered, dated: dated, taxed: taxed);

  /// The least room in which every line keeps its one row, its day in it where the lines are [dated].
  static double oneRowRoom(BuildContext context, {required bool numbered, required bool dated, required bool taxed}) {
    final table = LineTable.of(context, 0, numbered: numbered, dated: dated, taxed: taxed);
    return math.max(table._tablet, table._needs(withDay: dated));
  }

  final double _room;
  final double _scale;
  final bool numbered;
  final bool dated;
  final bool taxed;

  // the size of text the reader's scale is measured at: a body text's
  static const double _probe = 14;

  // content-fit: a page of 768 less its margins holds every column and a readable text
  static const double _rowMinRoom = 768 - 2 * AppSpacing.lg;

  // a tablet held upright keeps the controls under the row, where a finger has room for them
  double get _tablet => 768 * _scale;

  /// The gap between two columns.
  static const double gap = AppSpacing.sm;

  // the buttons do not grow with the text
  static const double _button = KitMetrics.minTarget;

  // The widths of the columns of one row. content-fit: each holds its widest usual content in the five languages, measured
  // in the app's font: a heading of one word, 10 000,5, a flat rate's name, 12 450,00, 5,5 % and 12 450,00 €.
  static const double _rowNumber = 72;
  static const double _rowPosition = 24;
  static const double _rowQuantity = 72;
  static const double _rowUnit = 112;
  static const double _rowPrice = 88;
  static const double _rowRate = 96;
  static const double _rowTotal = 96;
  static const double _rowDay = 152;
  // content-fit: 24 characters of a description
  static const double _rowText = 192;

  /// The room one row takes with the least text, its removal in the opened part, and its day in it [withDay].
  double _needs({required bool withDay}) {
    final columns = (numbered ? _rowNumber : _rowPosition) +
        _rowText +
        _rowQuantity +
        _rowUnit +
        _rowPrice +
        (taxed ? _rowRate : 0) +
        (withDay ? _rowDay : 0) +
        _rowTotal;
    final gaps = 6 + (taxed ? 1 : 0) + (withDay ? 1 : 0);
    return columns * _scale + gaps * gap + _controls;
  }

  /// The controls every row ends with: the two arrows of a numbered line, and more.
  double get _controls => (numbered ? 2 * _button : 0) + _button;

  /// Whether a line is a row; a card otherwise.
  bool get rows => oneRow || _room / _scale >= _rowMinRoom;

  /// Whether the whole line is one row, its controls at its end; they stand under it otherwise.
  bool get oneRow => _room > _tablet && _room >= _needs(withDay: false);

  /// Whether the day is a column of its own.
  bool get dayInRow => dated && oneRow && _room >= _needs(withDay: true);

  /// Whether the removal of a line stands among its controls; in its opened part otherwise.
  bool get removeInRow => !oneRow || _room >= _needs(withDay: dayInRow) + _button;

  /// Whether the number of a line leads its row, in place of its position, which would say the same twice.
  bool get numberLeads => numbered && oneRow;

  /// The first column: the number of the line, or its position.
  double get lead => (numberLeads ? _rowNumber : _rowPosition) * _scale;
  double get quantity => (oneRow ? _rowQuantity : 80) * _scale;
  double get unit => _rowUnit * _scale;
  double get price => (oneRow ? _rowPrice : 96) * _scale;
  double get rate => (oneRow ? _rowRate : 104) * _scale;
  double get total => (oneRow ? _rowTotal : 88) * _scale;
  double get day => _rowDay * _scale;

  /// The number of a line where it does not lead the row: in the head of its card, or under its row.
  double get number => 128 * _scale;

  /// The width of the controls behind the total of one row.
  double get end => _controls + (removeInRow ? _button : 0);

  /// The width of the text of one row: what the other columns leave.
  double get text => _room - _needs(withDay: dayInRow) + _rowText * _scale - (removeInRow ? _button : 0);
}

/// The headings of the table, once above its rows. A screen reader hears each at its field instead.
class LineTableHead extends StatelessWidget {
  const LineTableHead({super.key, required this.table});

  final LineTable table;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    Widget word(String text, {TextAlign align = TextAlign.start}) =>
        Text(text, style: style, textAlign: align, maxLines: 2, overflow: TextOverflow.ellipsis);
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: LineTable.gap,
        children: [
          SizedBox(width: table.lead, child: table.numberLeads ? word(l.lineNumberLabel) : null),
          Expanded(child: word(l.standaloneInvoiceLineDescription)),
          SizedBox(width: table.quantity, child: word(l.standaloneInvoiceLineQuantity)),
          SizedBox(width: table.unit, child: word(l.standaloneInvoiceLineUnit)),
          SizedBox(width: table.price, child: word(l.standaloneInvoiceLinePrice)),
          if (table.taxed) SizedBox(width: table.rate, child: word(l.standaloneInvoiceLineRate)),
          if (table.dayInRow) SizedBox(width: table.day, child: word(l.orderFieldRequestedOn)),
          SizedBox(width: table.total, child: word(l.quoteTotal, align: TextAlign.end)),
          if (table.oneRow) SizedBox(width: table.end),
        ],
      ),
    );
  }
}

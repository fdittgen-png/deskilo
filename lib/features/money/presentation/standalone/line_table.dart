// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a quote, an order or an invoice as a table: when there is room for it, how wide each column is, and the
// headings that stand once above the rows.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_metrics.dart';

/// The measures of the table, at the size the person reads in: a larger text needs wider columns and leaves room for fewer.
class LineTable {
  const LineTable._(this._room, this._scale, {required this.numbered, required this.dated});

  /// The table in [room] of width; [numbered] where the lines carry numbers, [dated] where the lines' days differ.
  factory LineTable.of(BuildContext context, double room, {required bool numbered, required bool dated}) =>
      LineTable._(room, MediaQuery.textScalerOf(context).scale(_probe) / _probe, numbered: numbered, dated: dated);

  final double _room;
  final double _scale;
  final bool numbered;
  final bool dated;

  // the size of text the reader's scale is measured at: a body text's
  static const double _probe = 14;

  // content-fit: a page of 768 less its margins holds every column and a readable text
  static const double _rowMinRoom = 768 - 2 * AppSpacing.lg;
  // content-fit: the controls of a line fit behind its total and leave the text its width
  static const double _endMinRoom = 972;
  // content-fit: the same with the day each line is wanted by
  static const double _datedEndMinRoom = 1152;

  double get _measure => _room / _scale;

  /// Whether a line is one row; a card otherwise.
  bool get rows => _measure >= _rowMinRoom;

  /// Whether the controls of a line, and its day, stand in the row itself; under it, at its end, otherwise.
  bool get endInRow => _measure >= (dated ? _datedEndMinRoom : _endMinRoom);

  /// Whether the day is a column of its own.
  bool get dayInRow => dated && endInRow;

  double get position => 24 * _scale;
  double get quantity => 80 * _scale;
  double get unit => 112 * _scale;
  double get price => 96 * _scale;
  double get rate => 104 * _scale;
  double get total => 88 * _scale;
  double get day => 152 * _scale;
  double get number => (endInRow ? 72 : 128) * _scale;

  // the buttons do not grow with the text
  static const double _button = KitMetrics.minTarget;

  /// The width of the controls behind the total: the number and its two arrows, more, and the removal.
  double get end => (numbered ? number + 2 * _button : 0) + 2 * _button;
}

/// The headings of the table, once above its rows. A screen reader hears each at its field instead.
class LineTableHead extends StatelessWidget {
  const LineTableHead({super.key, required this.table, required this.taxed});

  final LineTable table;

  /// Whether the lines have a VAT column.
  final bool taxed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    Widget word(String text, {TextAlign align = TextAlign.start}) =>
        Text(text, style: style, textAlign: align, maxLines: 2, overflow: TextOverflow.ellipsis);
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: AppSpacing.sm,
        children: [
          SizedBox(width: table.position),
          Expanded(child: word(l.standaloneInvoiceLineDescription)),
          SizedBox(width: table.quantity, child: word(l.standaloneInvoiceLineQuantity)),
          SizedBox(width: table.unit, child: word(l.standaloneInvoiceLineUnit)),
          SizedBox(width: table.price, child: word(l.standaloneInvoiceLinePrice)),
          if (taxed) SizedBox(width: table.rate, child: word(l.standaloneInvoiceLineRate)),
          if (table.dayInRow) SizedBox(width: table.day, child: word(l.orderFieldRequestedOn)),
          SizedBox(width: table.total, child: word(l.quoteTotal, align: TextAlign.end)),
          if (table.endInRow)
            SizedBox(width: table.end, child: table.numbered ? word(l.lineNumberLabel) : null),
        ],
      ),
    );
  }
}

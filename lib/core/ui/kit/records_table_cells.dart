// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a records table lays its cells out: each in the width its column was
// given (records_table_fit.dart), the same in the header and in every row,
// with head and values on the same edge, and words on one line.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import 'records_table_fit.dart';
import 'records_table_model.dart';
import 'search_field.dart';

/// The filter field's width beside the chips.
const double _filterWidth = 280;

/// The field a table is filtered by typing in. [fieldKey] and [hint] are the
/// page's own, where its tests and its words name the search.
class RecordsFilterField extends StatelessWidget {
  const RecordsFilterField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.fieldKey,
    this.hint,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;
  final String? hint;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _filterWidth,
    child: AppSearchField(
      fieldKey: fieldKey ?? const ValueKey('records-filter'),
      clearKey: const ValueKey('records-filter-clear'),
      controller: controller,
      focusNode: focusNode,
      icon: Icons.filter_list,
      hint: hint ?? context.l10n.recordsFilter,
      dense: true,
      onChanged: onChanged,
    ),
  );
}

/// The cells of a row (or the header) in the columns of [fit], which gave each its width: the same in the header and in
/// every row, so they line up. In the [heading], a control's own padding stands outside the edge of the values.
Widget recordCells<T>(
  RecordFit<T> fit,
  List<Widget> cells, {
  Widget? leading,
  Widget? trailing,
  double? lineHeight,
  bool heading = false,
}) => Row(
  // #3614 — with [lineHeight], every cell is centred in the row's first
  // line: a cell that wraps (a state in two parts, #3773) grows downwards
  // and its neighbours stay level with its first line.
  crossAxisAlignment: lineHeight == null
      ? CrossAxisAlignment.center
      : CrossAxisAlignment.start,
  children: [
    ?leading,
    Expanded(
      child: Row(
        crossAxisAlignment: lineHeight == null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          for (final (i, c) in fit.columns.indexed)
            SizedBox(
              width: fit.widths[i],
              child: _recordCell(
                c,
                heading ? cells[i] : _oneLine(cells[i], cut: fit.cuts(i, cells[i])),
                lineHeight: lineHeight,
                outside: heading && c.sortKey != null ? AppSpacing.xs : 0,
              ),
            ),
        ],
      ),
    ),
    ?trailing,
  ],
);

/// One cell in its column, its value at the column's edge: the end for figures, else the start. [outside] is the padding
/// of a heading's control: it stands in the gap beside the column, which leaves the edge to the words.
Widget _recordCell<T>(
  RecordColumn<T> c,
  Widget cell, {
  required double outside,
  double? lineHeight,
}) {
  final figures = recordFigures(c.kind);
  // A gap between neighbours: an end-aligned amount never touches the column
  // after it.
  return Container(
    constraints: BoxConstraints(minHeight: lineHeight ?? 0),
    padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm - outside),
    child: Align(
      heightFactor: 1,
      alignment: c.atEnd
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: figures == null
          ? cell
          : DefaultTextStyle.merge(style: figures, child: cell),
    ),
  );
}

/// A cell of plain words takes the lines the words themselves have, one unless they are written on several, and ends in
/// "…" where it is [cut]: the whole text then comes with the pointer. A screen reader always reads the whole text, and a
/// row's menu says it to a finger and to the keyboard.
Widget _oneLine(Widget cell, {required bool cut}) {
  final line = switch (cell) {
    Text(:final data?, maxLines: null) => DefaultTextStyle.merge(
      maxLines: '\n'.allMatches(data).length + 1,
      overflow: TextOverflow.ellipsis,
      child: cell,
    ),
    _ => cell,
  };
  final words = cut ? recordWords(cell) : null;
  if (words == null || words.isEmpty) return line;
  return Tooltip(
    message: words,
    // A long press belongs to the row's menu, which says the text too.
    triggerMode: TooltipTriggerMode.manual,
    excludeFromSemantics: true,
    child: line,
  );
}

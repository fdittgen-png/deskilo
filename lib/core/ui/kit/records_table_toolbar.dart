// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 — the records table's toolbar: the filter, the chips with their
// counts, and the column choice. #4858 — on a phone the chips are one row
// that scrolls sideways and says so (EdgeFadeScroll, the filter row of
// Alerts and the Agenda), never five rows of chips above the first record;
// the column choice is left out there, because a phone shows cards.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../edge_fade_scroll.dart';
import 'records_table_cells.dart';
import 'records_table_controller.dart';
import 'records_table_model.dart';

class RecordsToolbar<T> extends StatelessWidget {
  const RecordsToolbar({
    required this.controller,
    required this.filter,
    required this.columns,
    required this.onToggleColumn,
    required this.compact,
    this.counted = true,
    this.fieldKey,
    this.hint,
    super.key,
  });

  /// The table's query, chips, rows and hidden columns.
  final RecordsController<T> controller;

  /// The filter field's text and focus.
  final ({TextEditingController text, FocusNode focus}) filter;
  final List<RecordColumn<T>> columns;
  final ValueChanged<String> onToggleColumn;

  /// A phone: the chips on one sideways row, no column choice.
  final bool compact;

  /// Whether the chips say how many rows they keep ([RecordsTable.counted]).
  final bool counted;
  final Key? fieldKey;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final counts = chipCounts(
      c.rows,
      c.query.text,
      searchText: c.searchText,
      rankOf: c.rankOf,
      chips: c.chips,
    );
    final field = RecordsFilterField(
      controller: filter.text,
      focusNode: filter.focus,
      fieldKey: fieldKey,
      hint: hint,
      onChanged: (t) => c.setQuery(c.query.copyWith(text: t)),
    );
    final chips = [
      for (final chip in c.chips)
        FilterChip(
          key: ValueKey('records-chip-${chip.id}'),
          label: Text(counted ? '${chip.label} ${counts[chip.id] ?? 0}' : chip.label),
          selected: c.query.chip == chip.id,
          onSelected: (on) =>
              c.setQuery(c.query.copyWith(chip: () => on ? chip.id : null)),
        ),
    ];
    const padding = EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.md,
      AppSpacing.xs,
    );
    if (compact) {
      return Padding(
        padding: padding.copyWith(left: 0, right: 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: field,
            ),
            if (chips.isNotEmpty)
              EdgeFadeScroll(
                key: const ValueKey('records-chips'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                ),
                child: Row(spacing: AppSpacing.sm, children: chips),
              ),
          ],
        ),
      );
    }
    // #3615 — the filter and the chips start the row, never centred in it.
    return Container(
      alignment: AlignmentDirectional.centerStart,
      padding: padding,
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          field,
          ...chips,
          if (columns.any((col) => col.hideable)) _columnChoice(context),
        ],
      ),
    );
  }

  Widget _columnChoice(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final col in columns)
        if (col.hideable)
          CheckboxMenuButton(
            key: ValueKey('records-column-${col.id}'),
            value: !controller.hidden.contains(col.id),
            onChanged: (_) => onToggleColumn(col.id),
            child: Text(col.label),
          ),
    ],
    builder: (context, menu, _) => IconButton(
      key: const ValueKey('records-columns'),
      tooltip: context.l10n.recordsColumns,
      icon: const Icon(Icons.view_column_outlined),
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

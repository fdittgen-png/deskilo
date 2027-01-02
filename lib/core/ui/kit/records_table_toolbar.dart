// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 — the records table's toolbar: the filter, the chips with their
// counts, and the column choice. #4858 — on a phone the chips are one row
// that scrolls sideways and says so (EdgeFadeScroll, the filter row of
// Alerts and the Agenda), never five rows of chips above the first record;
// the column choice is left out there, because a phone shows cards.
//
// A filter with nothing behind it is not offered, unless it is chosen: a
// person reads what there is. What is behind it is counted over every record
// read, whatever is typed, so typing takes no filter away; where the records
// are not all read, a filter that finds none so far stays. And none goes
// while the pointer or the keyboard's focus is among them.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../edge_fade_scroll.dart';
import 'records_table_cells.dart';
import 'records_table_controller.dart';
import 'records_table_model.dart';

class RecordsToolbar<T> extends StatefulWidget {
  const RecordsToolbar({
    required this.controller,
    required this.filter,
    required this.columns,
    required this.onToggleColumn,
    required this.compact,
    this.counted = true,
    this.complete = true,
    this.served,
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

  /// Whether every record is read ([RecordsTable.complete]): only then is a filter that finds none empty.
  final bool complete;

  /// How many records each chip holds over all a server has; null where the rows held are counted.
  final Map<String, int>? served;
  final Key? fieldKey;
  final String? hint;

  @override
  State<RecordsToolbar<T>> createState() => _RecordsToolbarState<T>();
}

class _RecordsToolbarState<T> extends State<RecordsToolbar<T>> {
  /// The filters offered now, by id.
  Set<String> _offered = const {};
  bool _pointed = false;
  bool _focused = false;

  /// The filters there is something behind, the one chosen, and those already offered while somebody is at them.
  List<RecordChip<T>> _chips(Map<String, int> counts) {
    final c = widget.controller;
    final typed = c.query.text.trim().isNotEmpty;
    final behind = !typed || widget.served != null ? counts : chipCounts(c.rows, '', searchText: c.searchText, chips: c.chips);
    final held = _pointed || _focused;
    final offered = [
      for (final chip in c.chips)
        if (chip.id == c.query.chip ||
            (behind[chip.id] ?? 0) > 0 ||
            (chip.total == null && widget.served == null && !(widget.counted && widget.complete)) ||
            // a server counts what the text finds: typing takes no filter away there either
            ((held || (typed && widget.served != null)) && _offered.contains(chip.id)))
          chip,
    ];
    _offered = {for (final chip in offered) chip.id};
    return offered;
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _pointed = true),
    onExit: (_) => setState(() => _pointed = false),
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (on) {
        if (mounted) setState(() => _focused = on);
      },
      child: _bar(context),
    ),
  );

  Widget _bar(BuildContext context) {
    final c = widget.controller;
    final counted = widget.counted;
    final counts = widget.served ?? chipCounts(
      c.rows,
      c.query.text,
      searchText: c.searchText,
      rankOf: c.rankOf,
      chips: c.chips,
    );
    final field = RecordsFilterField(
      controller: widget.filter.text,
      focusNode: widget.filter.focus,
      fieldKey: widget.fieldKey,
      hint: widget.hint,
      onChanged: (t) => c.setQuery(c.query.copyWith(text: t)),
    );
    final chips = [
      for (final chip in _chips(counts))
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
    if (widget.compact) {
      // as wide as the list, so that it starts where the cards do with one filter in it as with five
      return Container(
        width: double.infinity,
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
          if (widget.columns.any((col) => col.hideable)) _columnChoice(context),
        ],
      ),
    );
  }

  Widget _columnChoice(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final col in widget.columns)
        if (col.hideable)
          CheckboxMenuButton(
            key: ValueKey('records-column-${col.id}'),
            value: !widget.controller.hidden.contains(col.id),
            onChanged: (_) => widget.onToggleColumn(col.id),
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

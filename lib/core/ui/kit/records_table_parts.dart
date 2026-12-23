// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 (desk K1) — the parts a records table is drawn from: its header (the
// sort controls and the select-shown box), a row (its cells, its tick, its
// first action and the rest behind ⋯) and what a table that could not be read
// says. A row's actions open in the kit's RowMenu (#3611).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../cache/read_failure.dart';
import '../../l10n/context_l10n.dart';
import '../../shortcuts/app_shortcuts.dart';
import '../../theme/app_spacing.dart';
import 'records_table_cells.dart';
import 'records_table_model.dart';
import 'row_menu.dart';

/// The header: a label per column (a sort control where it sorts), the
/// box that selects what is shown, and room for the row's actions.
class RecordsHeader<T> extends StatelessWidget {
  const RecordsHeader({
    required this.columns,
    required this.query,
    required this.onSort,
    required this.shown,
    required this.selectedShown,
    required this.onSelectShown,
    required this.selectable,
    required this.actionsWidth,
    this.dense = false,
    this.mins = const {},
    super.key,
  });

  /// Whether the rows under it are a mouse's short rows.
  final bool dense;

  /// The narrowest width of each column (#4035).
  final Map<String, double> mins;

  final List<RecordColumn<T>> columns;
  final RecordsQuery query;
  final ValueChanged<String> onSort;
  final int shown;
  final int selectedShown;
  final ValueChanged<bool> onSelectShown;
  final bool selectable;
  final double actionsWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget label(RecordColumn<T> c) {
      final text = Text(c.label.toUpperCase(), style: style);
      if (c.sortKey == null) return text;
      final on = query.sortColumn == c.id;
      return TextButton.icon(
        key: ValueKey('records-sort-${c.id}'),
        style: TextButton.styleFrom(
          foregroundColor: theme.colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        ),
        onPressed: () => onSort(c.id),
        iconAlignment: IconAlignment.end,
        icon: Icon(
          on && !query.ascending ? Icons.arrow_downward : Icons.arrow_upward,
          size: AppSpacing.md,
          color: on ? null : Colors.transparent,
        ),
        label: Tooltip(message: l10n.recordsSortBy(c.label), child: text),
      );
    }

    final all = shown > 0 && selectedShown == shown;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: recordCells(
        columns,
        [for (final c in columns) label(c)],
        mins: mins,
        leading: selectable
            ? Checkbox(
                key: const ValueKey('records-select-shown'),
                visualDensity: _rowDensity(
                  dense ? recordRowHeight : kMinInteractiveDimension,
                ),
                tristate: true,
                value: all ? true : (selectedShown == 0 ? false : null),
                semanticLabel: l10n.recordsSelectShown(shown),
                onChanged: (_) => onSelectShown(!all),
              )
            : null,
        trailing: SizedBox(width: actionsWidth),
      ),
    );
  }
}

/// One row: its tick, its cells, its first action (always there for a finger,
/// with a mouse while the row is hovered or focused) and every action behind ⋯ (also on the secondary click and a long press).
class RecordRow<T> extends StatefulWidget {
  const RecordRow({
    required this.row,
    required this.columns,
    required this.actions,
    required this.onOpen,
    required this.selected,
    required this.onTick,
    required this.focused,
    required this.minHeight,
    required this.selectable,
    this.name,
    this.menuKey,
    this.mins = const {},
    super.key,
  });

  /// The narrowest width of each column (#4035).
  final Map<String, double> mins;

  /// How the row is called, so that its menu says whose actions it holds.
  final String? name;

  /// The table's handle on this row's menu: its context-menu key opens the
  /// menu of the row the arrows stand on.
  final GlobalKey<RowMenuState>? menuKey;

  final T row;
  final List<RecordColumn<T>> columns;
  final List<RecordAction<T>> actions;
  final VoidCallback onOpen;
  final bool selected;
  final ValueChanged<bool> onTick;
  final bool focused;
  final double minHeight;
  final bool selectable;

  @override
  State<RecordRow<T>> createState() => _RecordRowState<T>();
}

class _RecordRowState<T> extends State<RecordRow<T>> {
  final _ownMenu = GlobalKey<RowMenuState>();
  GlobalKey<RowMenuState> get _menu => widget.menuKey ?? _ownMenu;
  bool _hover = false;

  /// The row's actions in the kit's one menu (#3611): the ⋯ button, a
  /// secondary click, a long press, the context-menu key and Shift+F10.
  List<RowAction> get _rowActions => [
    for (final a in widget.actions)
      RowAction(
        id: a.id,
        label: a.label,
        icon: a.icon,
        destructive: a.destructive,
        disabledReason: a.unavailable,
        onSelected: () => a.onRun(widget.row),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final first = widget.actions.where((a) => a.inRow).firstOrNull;
    // With a mouse the row is short, and so are its controls (#3605: every
    // row action is also reached by the keyboard and the menu).
    final side = widget.minHeight;
    final dense = side < kMinInteractiveDimension;
    // A finger has no hover: what it cannot call up is always there.
    final showFirst = first != null && (!dense || _hover || widget.focused);
    final buttonStyle = IconButton.styleFrom(
      tapTargetSize: dense
          ? MaterialTapTargetSize.shrinkWrap
          : MaterialTapTargetSize.padded,
      fixedSize: Size.square(side),
      minimumSize: Size.square(side),
      padding: EdgeInsets.zero,
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: RowMenu(
        key: _menu,
        actions: _rowActions,
        keyPrefix: 'records-action',
        button: RowMenuButton.none,
        // #3891 — the table is one Tab stop and the arrows walk its rows
        // (a long table is not hundreds of stops): what is in a row takes
        // no focus of its own; Enter opens, Space ticks, the context-menu
        // key opens the row's actions.
        child: ExcludeFocus(
          child: Material(
          color: widget.selected
              ? theme.colorScheme.secondaryContainer
              : widget.focused
              ? theme.colorScheme.surfaceContainerHighest
              : Colors.transparent,
          child: InkWell(
            onTap: widget.onOpen,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.minHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: recordCells(
                  widget.columns,
                  [for (final c in widget.columns) c.cell(context, widget.row)],
                  mins: widget.mins,
                  lineHeight: widget.minHeight,
                  leading: widget.selectable
                      ? Checkbox(
                          visualDensity: _rowDensity(side),
                          semanticLabel: l10n.recordsSelectRow,
                          value: widget.selected,
                          onChanged: (v) => widget.onTick(v ?? false),
                        )
                      : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showFirst && first.unavailable == null)
                        IconButton(
                          style: buttonStyle,
                          tooltip: first.label,
                          icon: Icon(first.icon),
                          onPressed: () => first.onRun(widget.row),
                        )
                      else
                        SizedBox(width: side),
                      if (widget.actions.isNotEmpty)
                        Builder(
                          builder: (anchor) => IconButton(
                            key: const ValueKey('records-action-more'),
                            style: buttonStyle,
                            tooltip: switch (widget.name) {
                              final name? when name.isNotEmpty =>
                                l10n.recordsMoreActionsFor(name),
                              _ => l10n.recordsMoreActions,
                            },
                            icon: const Icon(Icons.more_horiz),
                            onPressed: () => unawaited(
                              _menu.currentState?.open(anchor: anchor),
                            ),
                          ),
                        )
                      else
                        SizedBox(width: side),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// The height of a desk row with a mouse; touched, a row is 48.
const double recordRowHeight = 36;

/// The density that makes a padded control exactly [side] high (a 48 one
/// loses 4 per density step).
VisualDensity _rowDensity(double side) {
  final step = (side - kMinInteractiveDimension) / 4;
  return VisualDensity(horizontal: step, vertical: step);
}

/// The width a row's actions take beside the cells: two controls as high
/// as the row.
double recordActionsWidth(double rowHeight) => 2 * rowHeight;

/// A row as a card, on a phone: its [words], which open it, its own [act]
/// under them, and its tick beside them where rows are selected.
class RowAsCard extends StatelessWidget {
  const RowAsCard({
    required this.rowKey,
    required this.words,
    required this.act,
    required this.onOpen,
    required this.selected,
    required this.onTick,
    super.key,
  });

  final String rowKey;
  final Widget words;
  final Widget? act;
  final VoidCallback onOpen;
  final bool selected;

  /// Null in a table whose rows are not selected.
  final ValueChanged<bool>? onTick;

  @override
  Widget build(BuildContext context) {
    final tick = onTick;
    // The card's words name its tap; its tick is a visible box beside it.
    final tap = MergeSemantics(
      child: InkWell(
        key: ValueKey('records-card-$rowKey'),
        onTap: onOpen,
        // parity: records-card-tick
        onLongPress: tick == null ? null : () => tick(!selected),
        child: words,
      ),
    );
    final card = switch (act) {
      null => tap,
      final act => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tap,
          Align(alignment: AlignmentDirectional.centerEnd, child: act),
        ],
      ),
    };
    if (tick == null) return card;
    return Row(
      children: [
        Checkbox(
          key: ValueKey('records-card-tick-$rowKey'),
          semanticLabel: context.l10n.recordsSelectRow,
          value: selected,
          onChanged: (v) => tick(v ?? false),
        ),
        Expanded(child: card),
      ],
    );
  }
}

/// The keys a table answers to: / filters, ↑ ↓ move, Enter opens, Space
/// ticks, Ctrl/⌘+A selects what is shown.
final Map<ShortcutActivator, Intent> recordsShortcuts = {
  // #3610 — the registry's filter key: the `/` typed, on any layout.
  for (final a in appShortcut(AppShortcutId.filter).activators)
    a: const _FocusFilter(),
  const SingleActivator(LogicalKeyboardKey.arrowDown): const _Move(1),
  const SingleActivator(LogicalKeyboardKey.arrowUp): const _Move(-1),
  const SingleActivator(LogicalKeyboardKey.enter): const _Open(),
  const SingleActivator(LogicalKeyboardKey.space): const _Tick(),
  const SingleActivator(LogicalKeyboardKey.keyA, control: true):
      const _SelectShown(),
  const SingleActivator(LogicalKeyboardKey.keyA, meta: true):
      const _SelectShown(),
  // #3891 — the row's actions, as in every row of the kit (RowMenu).
  const SingleActivator(LogicalKeyboardKey.contextMenu): const _RowMenu(),
  const SingleActivator(LogicalKeyboardKey.f10, shift: true):
      const _RowMenu(),
};

/// The table's keyboard actions, wired by the table.
Map<Type, Action<Intent>> recordsActions({
  required VoidCallback focusFilter,
  required ValueChanged<int> move,
  required VoidCallback open,
  required VoidCallback tick,
  required VoidCallback selectShown,
  required VoidCallback rowMenu,
}) => {
  _FocusFilter: CallbackAction<_FocusFilter>(onInvoke: (_) => focusFilter()),
  _Move: CallbackAction<_Move>(onInvoke: (i) => move(i.by)),
  _Open: CallbackAction<_Open>(onInvoke: (_) => open()),
  _Tick: CallbackAction<_Tick>(onInvoke: (_) => tick()),
  _SelectShown: CallbackAction<_SelectShown>(onInvoke: (_) => selectShown()),
  _RowMenu: CallbackAction<_RowMenu>(onInvoke: (_) => rowMenu()),
};

class _RowMenu extends Intent {
  const _RowMenu();
}

class _FocusFilter extends Intent {
  const _FocusFilter();
}

class _Move extends Intent {
  const _Move(this.by);
  final int by;
}

class _Open extends Intent {
  const _Open();
}

class _Tick extends Intent {
  const _Tick();
}

class _SelectShown extends Intent {
  const _SelectShown();
}

/// What a table says when its rows could not be read, with the way to retry.
/// #4097 — a refusal (told by the error's type and code, not its message)
/// says the person has no access, in the shared read state's words; "Try
/// again" stays, as on every read (#3061): access may just have been given.
class RecordsFailed extends StatelessWidget {
  const RecordsFailed({required this.onRetry, this.error, super.key});

  final VoidCallback? onRetry;

  /// Why the read failed; null says the plain failure.
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final denied =
        error != null && classifyReadFailure(error!) == ReadFailure.denied;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            denied ? l10n.readStateDenied : l10n.recordsFailed,
            key: ValueKey(denied ? 'records-denied' : 'records-failed'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (onRetry case final retry?)
            FilledButton(
              key: const ValueKey('records-retry'),
              onPressed: retry,
              child: Text(l10n.recordsTryAgain),
            ),
        ],
      ),
    );
  }
}

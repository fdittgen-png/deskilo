// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the editor's grid: each cell drawn at its place and span, a tap selects it; a long press (a mouse: a press)
// drags it and a handle resizes it (#4448 C, till_layout_drag.dart), arrow keys step it; the toolbar of the selected cell
// moves and resizes it one step at a time, every button disabled when its step would not fit; the picker of a new widget.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_item.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_layout_edits.dart';
import 'till_layout_drag.dart';
import 'till_layout_words.dart';

/// The height of one grid row in the editor.
const double _rowHeight = 56;

/// What a drag in progress does: move cell [index], or resize it.
typedef _Drag = ({int index, bool resize, Offset offset});

class TillLayoutCanvas extends StatefulWidget {
  const TillLayoutCanvas({
    super.key,
    required this.grid,
    required this.selected,
    required this.onSelect,
    this.onMove,
    this.onResize,
    this.onStep,
  });

  final TillGrid grid;
  final int? selected;
  final ValueChanged<int> onSelect;

  /// A drag's drop: the cell and the column and row it lands on (#4448 C). Null: no dragging.
  final void Function(int index, int col, int row)? onMove;

  /// A resize handle's release: the cell and its new span. Null: no handle.
  final void Function(int index, int colSpan, int rowSpan)? onResize;

  /// An arrow key on the selected cell: one step, as the toolbar's buttons. Null: no keys.
  final ValueChanged<TillCellStep>? onStep;

  @override
  State<TillLayoutCanvas> createState() => _TillLayoutCanvasState();
}

class _TillLayoutCanvasState extends State<TillLayoutCanvas> {
  final _focus = FocusNode(debugLabel: 'till-layout-canvas');
  _Drag? _drag;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _select(int i) {
    widget.onSelect(i);
    _focus.requestFocus();
  }

  /// Where the drag in progress would put its cell: its column, row and span, and whether it fits there.
  (TillCell, bool) _target(_Drag d, double colWidth) {
    final c = widget.grid.cells[d.index];
    final dc = (d.offset.dx / colWidth).round();
    final dr = (d.offset.dy / _rowHeight).round();
    if (d.resize) {
      final next = c.moved(colSpan: c.colSpan + dc, rowSpan: c.rowSpan + dr);
      return (next, resizeCellTo(widget.grid, d.index, next.colSpan, next.rowSpan) != null);
    }
    final next = c.moved(col: c.col + dc, row: c.row + dr);
    return (next, moveCellTo(widget.grid, d.index, next.col, next.row) != null);
  }

  void _end(double colWidth) {
    final d = _drag;
    if (d == null) return;
    final (cell, fits) = _target(d, colWidth);
    setState(() => _drag = null);
    if (!fits) return; // the cell goes back where it was
    if (d.resize) {
      widget.onResize?.call(d.index, cell.colSpan, cell.rowSpan);
    } else {
      widget.onMove?.call(d.index, cell.col, cell.row);
    }
  }

  Map<ShortcutActivator, VoidCallback> get _keys {
    final step = widget.onStep;
    if (step == null || widget.selected == null) return const {};
    void go(TillCellStep s) {
      if (stepCell(widget.grid, widget.selected!, s) != null) step(s);
    }

    return {
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(TillCellStep.left),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(TillCellStep.right),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => go(TillCellStep.up),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => go(TillCellStep.down),
      const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () => go(TillCellStep.narrower),
      const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () => go(TillCellStep.wider),
      const SingleActivator(LogicalKeyboardKey.arrowUp, shift: true): () => go(TillCellStep.shorter),
      const SingleActivator(LogicalKeyboardKey.arrowDown, shift: true): () => go(TillCellStep.taller),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final grid = widget.grid;
    final sel = widget.selected;
    return LayoutBuilder(
      builder: (context, box) {
        final colWidth = box.maxWidth / grid.cols;
        Rect rectOf(TillCell c) => Rect.fromLTWH(c.col * colWidth, c.row * _rowHeight, c.colSpan * colWidth, c.rowSpan * _rowHeight);
        final drag = _drag;
        final ghost = drag == null ? null : _target(drag, colWidth);
        final handleOn = widget.onResize != null && sel != null && sel < grid.cells.length && drag == null;
        return CallbackShortcuts(
          bindings: _keys,
          child: Focus(
            focusNode: _focus,
            child: Container(
              key: const ValueKey('till-layout-canvas'),
              height: grid.rows * _rowHeight,
              decoration: BoxDecoration(border: Border.all(color: scheme.outlineVariant)),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < grid.cells.length; i++)
                    Positioned.fromRect(
                      rect: rectOf(grid.cells[i]).shift(drag != null && drag.index == i && !drag.resize ? drag.offset : Offset.zero),
                      child: _cell(l10n, scheme, i, colWidth),
                    ),
                  if (ghost != null) Positioned.fromRect(rect: rectOf(ghost.$1), child: TillDragGhost(fits: ghost.$2)),
                  if (handleOn)
                    Positioned(
                      left: rectOf(grid.cells[sel]).right - tillResizeHandleSize + AppSpacing.xs,
                      top: rectOf(grid.cells[sel]).bottom - tillResizeHandleSize + AppSpacing.xs,
                      child: TillResizeHandle(
                        key: const ValueKey('till-layout-resize'),
                        tooltip: l10n.tillLayoutResizeHandle,
                        onStart: () => setState(() => _drag = (index: sel, resize: true, offset: Offset.zero)),
                        onMove: (o) => setState(() => _drag = (index: sel, resize: true, offset: o)),
                        onEnd: () => _end(colWidth),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cell(AppLocalizations l10n, ColorScheme scheme, int i, double colWidth) {
    final c = widget.grid.cells[i];
    final tile = Padding(
      padding: AppSpacing.xsAll,
      child: Semantics(
        label: l10n.tillLayoutCellSemantics(tillCellLabel(l10n, c), c.col + 1, c.row + 1, c.colSpan, c.rowSpan),
        hint: widget.onMove == null ? null : l10n.tillLayoutCellDragHint,
        selected: i == widget.selected,
        child: Material(
          color: i == widget.selected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: AppRadius.smAll,
          child: InkWell(
            key: ValueKey('till-layout-cell-$i'),
            onTap: () => _select(i),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: ExcludeSemantics(
                  child: Text(tillCellLabel(l10n, c), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.onMove == null) return tile;
    return TillCellGestures(
      onStart: () {
        _select(i);
        setState(() => _drag = (index: i, resize: false, offset: Offset.zero));
      },
      onMove: (o) => setState(() => _drag = (index: i, resize: false, offset: o)),
      onEnd: () => _end(colWidth),
      child: tile,
    );
  }
}


class TillCellToolbar extends StatelessWidget {
  const TillCellToolbar({super.key, required this.grid, required this.index, required this.onStep, required this.onRemove});

  final TillGrid grid;
  final int index;
  final ValueChanged<TillCellStep> onStep;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final (step, words, icon) in tillSteps(l10n))
          IconButton.outlined(
            key: tillStepKey(step),
            tooltip: words,
            icon: Icon(icon),
            onPressed: stepCell(grid, index, step) == null ? null : () => onStep(step),
          ),
        IconButton.outlined(
          key: const ValueKey('till-layout-remove'),
          tooltip: l10n.tillLayoutRemoveCell,
          icon: const Icon(Icons.delete_outline),
          onPressed: onRemove,
        ),
      ],
    );
  }
}

/// A widget chosen in the picker: its kind and, for a key, what it sells or runs.
typedef TillPickedWidget = ({TillWidgetKind kind, Map<String, Object?> params});

/// One choice of a picker sheet: a heading line when [heading] is given, then a tile per [choices] entry.
/// A choice in a sheet, under [heading]: the till to copy a layout to.
Future<T?> showTillChoice<T>(BuildContext context, String heading, List<(T, String, String)> choices) => _choose(context, choices, heading: heading);

Future<T?> _choose<T>(BuildContext context, List<(T, String, String)> choices, {String? heading, Widget? help}) => showAppSheet<T>(
  context: context,
  showDragHandle: true,
  builder: (c) => ListView(
    shrinkWrap: true,
    children: [
      if (heading != null) ListTile(title: Text(heading, style: Theme.of(c).textTheme.titleMedium), trailing: help),
      for (final (value, key, words) in choices) ListTile(key: ValueKey(key), title: Text(words), onTap: () => Navigator.of(c).pop(value)),
    ],
  ),
);

/// Asks which widget to add: a tool, a function key with its function, or an item key with an item of the business.
/// #4578 -- with [passes], the studio's passes too (while the business's session passes are on).
Future<TillPickedWidget?> showTillWidgetPicker(BuildContext context, Future<List<ServiceItem>> Function() loadItems,
    {List<String> pages = const [], bool passes = false}) async {
  final l10n = context.l10n;
  final kind = await _choose(
    context,
    heading: l10n.tillLayoutAdd,
    help: HelpDot(l10n.tillLayoutCatalogueHelp, anchor: MoneyHelpAnchor.moneyTillLayoutCatalogue),
    [
    for (final k in TillWidgetKind.values)
      if ((k.onTill || (passes && k == TillWidgetKind.studioPasses)) && (k != TillWidgetKind.categoryKey || pages.length > 1))
        (k, 'till-layout-add-${k.wire}', tillWidgetName(l10n, k)),
  ]);
  if (kind == null || !context.mounted) return null;
  return switch (kind) {
    TillWidgetKind.functionKey => _pickFunction(context, kind),
    TillWidgetKind.itemKey => _pickItem(context, loadItems, kind),
    TillWidgetKind.categoryKey => _pickPage(context, pages, kind),
    _ => (kind: kind, params: const <String, Object?>{}),
  };
}

Future<TillPickedWidget?> _pickFunction(BuildContext context, TillWidgetKind kind) async {
  final l10n = context.l10n;
  final f = await _choose(context, heading: l10n.tillLayoutChooseFunction, [
    for (final f in TillFunction.values)
      if (f != TillFunction.unknown) (f, 'till-layout-fn-${f.wire}', tillFunctionName(l10n, f)),
  ]);
  return f == null ? null : (kind: kind, params: {tillCellFunctionParam: f.wire});
}

/// A category key opens another page of the layout: which one.
Future<TillPickedWidget?> _pickPage(BuildContext context, List<String> pages, TillWidgetKind kind) async {
  final page = await _choose(context, heading: context.l10n.tillLayoutChoosePage, [
    for (var i = 0; i < pages.length; i++) (i, 'till-layout-page-pick-$i', pages[i]),
  ]);
  return page == null ? null : (kind: kind, params: tillCategoryKeyParams(page, pages[page]));
}

Future<TillPickedWidget?> _pickItem(BuildContext context, Future<List<ServiceItem>> Function() loadItems, TillWidgetKind kind) async {
  final l10n = context.l10n;
  final items = await loadItems();
  if (!context.mounted) return null;
  final item = await _choose(context, heading: l10n.tillLayoutChooseItem, [
    for (final s in items) if (s.active) (s, 'till-layout-item-${s.id}', s.name),
  ]);
  return item == null ? null : (kind: kind, params: tillItemKeyParams(item.id, item.name));
}

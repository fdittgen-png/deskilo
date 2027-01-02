// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/edge_fade_scroll.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_pdf_template.dart';
import 'report_line_drag.dart';
import 'report_page_style.dart';
import 'report_visual_editor_actions.dart';
import 'report_visual_line.dart';

export 'report_visual_line.dart' show ReportLineKind, ReportVisualLine;


/// The DESIGN band editor (#498) — a real WYSIWYG surface in the
/// FastReport tradition: the band renders STYLED, exactly as the
/// document lays it out (title typography, small print, real
/// side-by-side columns, table rows, images), with `{{ field }}` and
/// `{% logic %}` shown as highlighted tokens the way report designers
/// show data fields. Tap any element to edit it in place — in its own
/// typography (#822) — and the toolbar under the active element changes
/// its type, inserts a typed element below, moves it (or drags it —
/// #822), sends it to another band, inserts a data field at the
/// cursor, or deletes it. Every change serializes straight back into
/// [controller], so the markup mode, save, preview and PDF always see
/// the same bands.
class ReportVisualEditor extends ConsumerStatefulWidget {
  const ReportVisualEditor({
    super.key,
    required this.controller,
    required this.label,
    required this.bandKey,
    this.bandChoices = const {},
    this.onMoveToBand,
    this.textKeys = const [],
    this.paper = Paper.a4,
  });

  /// #4119 — the sheet the band sits on: the width a dragged element keeps.
  final Paper paper;

  final TextEditingController controller;
  final String label;
  final String bandKey;

  /// #822 — the OTHER bands (key → label) an element can be sent to.
  final Map<String, String> bandChoices;

  /// #880 — the owner's text keys the field picker offers.
  final List<String> textKeys;

  /// #822 — called when an element leaves for [bandChoices]' band; the
  /// host appends it there.
  final void Function(ReportVisualLine line, String targetBand)?
      onMoveToBand;

  @override
  ConsumerState<ReportVisualEditor> createState() =>
      ReportVisualEditorState();
}

class ReportVisualEditorState extends ConsumerState<ReportVisualEditor>
    with ReportVisualEditorActions {
  @override
  late List<ReportVisualLine> visualLines;
  @override
  int? visualEditing;
  @override
  final visualEditController = TextEditingController();
  @override
  final visualLineFocus = FocusNode(debugLabel: 'the selected report line', canRequestFocus: false, skipTraversal: true);

  @override
  void initState() {
    super.initState();
    visualLines = widget.controller.text.isEmpty
        ? []
        : widget.controller.text
            .split('\n')
            .map(ReportVisualLine.parse)
            .toList();
  }

  @override
  void dispose() {
    visualEditController.dispose();
    visualLineFocus.dispose();
    super.dispose();
  }

  // #2386 — the operations; each body is in a part file.
  bool get hasSelection => visualHasSelectionImpl;
  void insertLine(ReportVisualLine line) => visualInsertLineImpl(line);
  @override Widget build(BuildContext context) => _buildImpl(context);

  /// Lets the section extensions rebuild (setState is protected).
  @override
  void visualUpdate(VoidCallback fn) => setState(fn);

  /// The active element: the in-place editor + its toolbar. Designer
  /// CHROME on the paper — deliberately styled as tooling, so the
  /// document content around it keeps reading like the document.
  Widget _editor(int index) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final line = visualLines[index];
    final side = ReportPageScale.onPage(context, KitMetrics.minTarget);
    final target = BoxConstraints(minWidth: side, minHeight: side);
    return Focus(
      focusNode: visualLineFocus,
      // the node was made to hold the focus of others only
      canRequestFocus: false,
      skipTraversal: true,
      child: Container(
      decoration: BoxDecoration(
        color: ReportPage.backdrop.withValues(alpha: .6),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        border: Border.all(color: theme.colorScheme.primary),
      ),
      padding: const EdgeInsets.symmetric(horizontal: KitMetrics.chipInset, vertical: AppSpacing.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (line.kind == ReportLineKind.image)
            visualImageControls(index, line)
          else if (line.hasContent)
            AppTextField(
              key: ValueKey('${widget.bandKey}-field-$index'),
              controller: visualEditController,
              label: '',
              autofocus: true,
              maxLines: null,
              onChanged: (_) => visualCommitEditing(),
              // #822 — edited in the element's OWN typography.
              style: reportLineEditStyle(line.kind),
              bare: true,
            )
          else
            Text(reportLineName(line.kind, l10n),
                style: const TextStyle(
                    fontSize: 11, color: ReportPage.chrome)),
          // A Wrap, not a Row: inside a column the toolbar is narrower
          // than its buttons, and a clipped Done button is no button.
          // #3970 — each button a target of the kit's size on screen,
          // however far the page is shrunk to fit.
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            visualKindMenu(
              key: ValueKey('${widget.bandKey}-type-$index'),
              tooltip: reportLineName(line.kind, l10n),
              onSelected: (kind) => visualMutate(() => line.kind = kind),
              child: Icon(reportLineIcon(line.kind),
                  size: 20, color: theme.colorScheme.primary),
            ),
            IconButton(
              tooltip: l10n.spaceMoveUp,
              key: ValueKey('${widget.bandKey}-up-$index'),
              icon: const Icon(Icons.arrow_upward, size: 16),
              constraints: target,
              onPressed: visualCanMove(index, -1) ? () => visualMove(index, -1) : null,
            ),
            IconButton(
              tooltip: l10n.spaceMoveDown,
              key: ValueKey('${widget.bandKey}-down-$index'),
              icon: const Icon(Icons.arrow_downward, size: 16),
              constraints: target,
              onPressed: visualCanMove(index, 1) ? () => visualMove(index, 1) : null,
            ),
            // #822 — insert a TYPED element below.
            visualKindMenu(
              key: ValueKey('${widget.bandKey}-insert-$index'),
              tooltip: l10n.reportDesignerInsert,
              onSelected: (kind) => visualInsertBelow(index, kind),
              child: const Padding(
                padding: EdgeInsets.all(KitMetrics.chipInset),
                child: Icon(Icons.add, size: 16),
              ),
            ),
            if (line.hasContent && line.kind != ReportLineKind.image)
              IconButton(
                key: ValueKey('${widget.bandKey}-fields-$index'),
                icon: const Icon(Icons.data_object, size: 16),
                tooltip: l10n.reportDesignerFields,
                constraints: target,
                onPressed: visualPickField,
              ),
            if (widget.bandChoices.isNotEmpty)
              ChoiceMenuButton<String>(
                key: ValueKey('${widget.bandKey}-moveto-$index'),
                tooltip: l10n.reportDesignerMoveTo,
                enabled: visualCanLeave(index),
                onSelected: (band) => visualSendTo(index, band),
                choices: () => [
                  for (final entry in widget.bandChoices.entries)
                    MenuChoice(
                      key: ValueKey(
                          '${widget.bandKey}-moveto-$index-${entry.key}'),
                      value: entry.key,
                      label: entry.value,
                    ),
                ],
                child: ConstrainedBox(
                  constraints: target,
                  child: const Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Padding(
                      padding: EdgeInsets.all(KitMetrics.chipInset),
                      child: Icon(Icons.drive_file_move_outline, size: 16),
                    ),
                  ),
                ),
              ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              key: ValueKey('${widget.bandKey}-delete-$index'),
              icon: const Icon(Icons.delete_outline, size: 16),
              constraints: target,
              onPressed: () => visualDelete(index),
            ),
            IconButton(
              tooltip: l10n.a11yFinishEditing,
              key: ValueKey('${widget.bandKey}-done-$index'),
              icon: const Icon(Icons.check, size: 16),
              constraints: target,
              onPressed: visualDeselect,
            ),
          ]),
        ],
      ),
      ),
    );
  }

  /// [child] at its [place] in the Tab order of the band, with all that stands in it: a selected line keeps its field and
  /// its toolbar together, also when they appear later than the lines around them.
  Widget _placed(num place, Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder(place.toDouble()),
        child: FocusTraversalGroup(child: child),
      );

  /// A line is lifted by a long press and is a place to drop: the line dropped on it lands before it.
  Widget _draggable(int index, Widget child) => ReportLineDropPlace(
        key: ValueKey('${widget.bandKey}-drop-$index'),
        accepts: (drag) => visualCanDrop(drag, index),
        onDrop: (drag) => visualDrop(drag, index),
        child: ReportLineDragSource(
          drag: (band: widget.bandKey, index: index, from: this),
          width: ReportPage.widthOf(widget.paper) - ReportPage.margins.horizontal,
          feedback: visualStyledContent(visualLines[index]),
          child: child,
        ),
      );

  /// The end of the band, which is all there is of an empty one: the button that adds a line, and the place to drop behind
  /// the last line.
  Widget _bandEnd(AppLocalizations l10n) => ReportLineDropPlace(
        key: ValueKey('${widget.bandKey}-drop-end'),
        accepts: (drag) => visualCanDrop(drag, visualLines.length),
        onDrop: (drag) => visualDrop(drag, visualLines.length),
        last: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (visualLines.isEmpty)
              Text(
                l10n.reportDesignEmpty,
                style:
                    const TextStyle(fontSize: 9, color: ReportPage.chrome),
              ),
            Align(
              alignment: Alignment.centerLeft,
              // #822 — the band's own insert palette: a TYPED element at
              // the end, not always a text line to retype.
              child: visualKindMenu(
                key: ValueKey('${widget.bandKey}-add'),
                tooltip: l10n.reportDesignerInsert,
                onSelected: (kind) => visualInsertBelow(visualLines.length - 1, kind),
                child: TextButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.reportVisualAddLine),
                  style: TextButton.styleFrom(
                    foregroundColor: ReportPage.chrome,
                    visualDensity: VisualDensity.compact,
                  ),
                  // The menu opens from the surrounding button.
                  onPressed: null,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _lineWidget(int index) {
    if (index == visualEditing) return _editor(index);
    final line = visualLines[index];
    return _draggable(
      index,
      InkWell(
        key: ValueKey('${widget.bandKey}-line-$index'),
        onTap: () => visualSelect(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KitMetrics.hairline),
          child: visualStyledContent(line),
        ),
      ),
    );
  }

  /// A tappable dashed group boundary (the `:::` / `|||` markers) —
  /// designer chrome, never printed.
  Widget _boundary(int index, {required bool split}) {
    if (index == visualEditing) return _editor(index);
    // The mark has no words of its own: it says what it is, and keeps the size of the page.
    return Semantics(
      button: true,
      label: reportLineName(split ? ReportLineKind.columnsSplit : ReportLineKind.columnsFence, context.l10n),
      child: InkWell(
        key: ValueKey('${widget.bandKey}-line-$index'),
        onTap: () => visualSelect(index),
        child: Container(
          height: 10,
          alignment: Alignment.center,
          child: Row(children: [
            Expanded(
              child: Container(
                height: 1,
                color: ReportPage.chrome.withValues(alpha: .5),
              ),
            ),
            Icon(
                split
                    ? Icons.vertical_split_outlined
                    : Icons.view_column_outlined,
                size: 10,
                color: ReportPage.chrome),
          ]),
        ),
      ),
    );
  }

  Widget _buildImpl(BuildContext context) {
    final l10n = context.l10n;
    final segments = visualSegments();
    // #548 — the band renders DIRECTLY on the page the designer
    // provides: no paper of its own, no theme colors. The strip above
    // it is the banded-designer idiom (DevExpress/Crystal): a labeled
    // chrome separator marking where the band begins.
    // Tab walks the lines in the order of the document, one column to its end before the next. Led by the places on the
    // screen it passes a line over, or comes back to one, where the lines of two columns stand at almost the same height.
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          padding: const EdgeInsets.symmetric(horizontal: KitMetrics.chipInset, vertical: AppSpacing.xxs),
          color: ReportPage.backdrop,
          child: Text(
            widget.label.toUpperCase(),
            style: const TextStyle(
              fontSize: 8,
              letterSpacing: 1.1,
              fontWeight: FontWeight.bold,
              color: ReportPage.chrome,
            ),
          ),
        ),
        // #498 — the data-field palette: tap to insert at the cursor
        // of the active element (the designer idiom).
        if (visualEditing != null &&
            visualLines[visualEditing!].hasContent &&
            visualLines[visualEditing!].kind != ReportLineKind.image)
          _placed(-1, SizedBox(
            height: 34,
            child: EdgeFadeScroll.around(
              builder: (context, controller) => ListView(
              key: ValueKey('${widget.bandKey}-palette'),
              controller: controller,
              scrollDirection: Axis.horizontal,
              children: [
                for (final field in InvoicePdfTemplate.placeholders)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ActionChip(
                      key: ValueKey('${widget.bandKey}-token-$field'),
                      visualDensity: VisualDensity.compact,
                      label: Text(field,
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 10)),
                      onPressed: () => visualInsertToken('{{ $field }}'),
                    ),
                  ),
              ],
            ),
            ),
          )),
        for (final segment in segments)
          switch (segment) {
            ReportLineSegment(:final index) => _placed(index, _lineWidget(index)),
            ReportGroupSegment(
              :final openIndex,
              :final columns,
              :final closeIndex,
            ) =>
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _placed(openIndex, _boundary(openIndex, split: false)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var c = 0; c < columns.length; c++) ...[
                        // before the first line of its column, after the last one of the column before
                        if (c > 0) _placed((columns[c].firstOrNull ?? closeIndex ?? visualLines.length) - .5, _splitHandle(columns, c)),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final index in columns[c])
                                _placed(index, _lineWidget(index)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (closeIndex != null)
                    _placed(closeIndex, _boundary(closeIndex, split: false)),
                ],
              ),
          },
        _placed(visualLines.length, _bandEnd(l10n)),
      ],
      ),
    );
  }

  /// The vertical `|||` handle between two columns — 16 wide, the
  /// PDF's column gutter, so column widths read true (#548).
  Widget _splitHandle(List<List<int>> columns, int column) {
    // The split marker sits right before this column's first line (or
    // right after the previous column's last line).
    final before = columns[column].isNotEmpty
        ? columns[column].first - 1
        : (columns[column - 1].isNotEmpty
            ? columns[column - 1].last + 1
            : null);
    // #3970 — the handle says what it is; it keeps the size of the page.
    return Semantics(
      button: before != null,
      label: context.l10n.reportLineColumnsSplit,
      child: InkWell(
        key: before == null
            ? null
            : ValueKey('${widget.bandKey}-line-$before'),
        onTap: before == null ? null : () => visualSelect(before),
        child: Container(
          width: 16,
          constraints: const BoxConstraints(minHeight: 24),
          alignment: Alignment.center,
          child: Container(
            width: 1,
            height: 24,
            color: ReportPage.chrome.withValues(alpha: .5),
          ),
        ),
      ),
    );
  }
}

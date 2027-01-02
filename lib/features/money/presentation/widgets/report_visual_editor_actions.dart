// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — what the visual report editor does with its lines: select, move,
// insert, delete, tokens and the styled rendering of one line. Split out of
// report_visual_editor.dart (was a part file with an extension on the state);
// the state keeps the lines, the selection and the edit controller and says
// so here as abstract members.
import 'package:deskilo_document_editor/deskilo_document_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../domain/invoice_report.dart';
import '../../providers/money_providers.dart';
import 'report_field_picker.dart';
import 'report_image_notice.dart';
import 'report_line_drag.dart';
import 'report_line_pairs.dart';
import 'report_page_style.dart';
import 'report_visual_editor.dart' show ReportVisualEditor;
import 'report_visual_line.dart';

mixin ReportVisualEditorActions on ConsumerState<ReportVisualEditor> {
  abstract List<ReportVisualLine> visualLines;
  abstract int? visualEditing;
  TextEditingController get visualEditController;

  /// What the field and the toolbar of the selected line stand in; takes no focus of its own.
  FocusNode get visualLineFocus;
  void visualUpdate(VoidCallback fn);


  /// #822 — whether an element is selected here (the host inserts an
  /// image after the selection of the band that has one).
  bool get visualHasSelectionImpl => visualEditing != null;

  /// Inserts [line] after the selection, or at the end. It goes to the end too when it carries a tag that would part a pair
  /// around the selection.
  void visualInsertLineImpl(ReportVisualLine line) {
    final next = visualEdit.insertAfterSelection(line);
    _visualPlace(_keepsPairs(next) ? next : visualEdit.insertBelow(visualLines.length - 1, line));
  }

  /// The elements and the selection as the package's value.
  ElementEdit<ReportVisualLine> get visualEdit =>
      ElementEdit(visualLines, selected: visualEditing);

  /// Takes the package's result as this editor's lines and selection.
  void visualAdopt(ElementEdit<ReportVisualLine> next) {
    visualLines = List.of(next.items);
    visualEditing = next.selected;
  }

  void visualSync() {
    widget.controller.text =
        visualLines.map((line) => line.serialize()).join('\n');
  }

  void visualCommitEditing() {
    final editing = visualEditing;
    if (editing == null) return;
    visualLines[editing].content = visualEditController.text;
    visualSync();
  }

  /// Opens the line at [index] for editing, the keyboard on it.
  void visualSelect(int index) {
    visualUpdate(() {
      visualCommitEditing();
      visualEditing = index;
      visualEditController.text = visualLines[index].content;
    });
    _visualFocusLine();
  }

  /// Puts the keyboard on the line just opened: on its field, or on the first tool of a line without one.
  ///
  /// The line that was chosen is gone with its focus, which then falls back to whatever had it before; the field's own
  /// wish for the focus does not count once anything had it. So it is given here, when the editor stands.
  void _visualFocusLine() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) visualLineFocus.traversalDescendants.firstOrNull?.requestFocus();
      });

  void visualDeselect() {
    visualUpdate(() {
      visualCommitEditing();
      visualEditing = null;
    });
  }

  void visualMutate(void Function() change) {
    visualUpdate(() {
      visualCommitEditing();
      change();
    });
    visualSync();
  }

  /// Whether this band keeps its pairs when [next] takes the place of its lines.
  bool _keepsPairs(ElementEdit<ReportVisualLine> next) =>
      reportMoveKeepsPairs(before: [visualLines], after: [next.items]);

  /// Whether the arrows may move the line at [index] by [delta]: it stays in the band and no pair is parted.
  bool visualCanMove(int index, int delta) {
    final to = index + delta;
    return to >= 0 && to < visualLines.length && _keepsPairs(visualEdit.moveBy(index, delta));
  }

  /// Moves the line at [index] by [delta] and keeps it open for editing.
  void visualMove(int index, int delta) {
    if (visualCanMove(index, delta)) _visualPlace(visualEdit.moveBy(index, delta));
  }

  /// Takes [next], whose selected line has just come to its place, and opens that line for editing.
  void _visualPlace(ElementEdit<ReportVisualLine> next) => visualMutate(() {
        visualAdopt(next);
        visualEditController.text = visualLines[next.selected!].content;
      });

  /// Whether [drag] may land before the line at [before], or at the end of the band when no line stands there: it comes to
  /// another place than its own, and neither band is left with half a pair.
  bool visualCanDrop(ReportLineDrag drag, int before) {
    final source = drag.from;
    final index = drag.index;
    if (!source.mounted || index >= source.visualLines.length) return false;
    if (drag.band == widget.bandKey) {
      return before != index && before != index + 1 && _keepsPairs(visualEdit.moveBefore(index, before));
    }
    return reportMoveKeepsPairs(
      before: [source.visualLines, visualLines],
      after: [
        source.visualEdit.remove(index).items,
        visualEdit.insertBelow(before - 1, source.visualLines[index]).items,
      ],
    );
  }

  /// Puts the line of [drag] before the line at [before]; a line of another band leaves that band.
  void visualDrop(ReportLineDrag drag, int before) {
    if (!visualCanDrop(drag, before)) return;
    _visualPlace(
      drag.band == widget.bandKey
          ? visualEdit.moveBefore(drag.index, before)
          : visualEdit.insertBelow(before - 1, drag.from.visualGiveAway(drag.index)),
    );
  }

  /// Takes the line at [index] out of this band and answers it, for the band it goes to.
  ReportVisualLine visualGiveAway(int index) {
    final line = visualLines[index];
    visualMutate(() => visualAdopt(visualEdit.remove(index)));
    return line;
  }

  /// Inserts an empty line of [kind] below the one at [index] and opens it for editing.
  void visualInsertBelow(int index, ReportLineKind kind) {
    visualMutate(() {
      visualAdopt(visualEdit.insertBelow(index, ReportVisualLine(kind, '')));
      visualEditController.text = '';
    });
    _visualFocusLine();
  }

  void visualDelete(int index) {
    visualMutate(() => visualAdopt(visualEdit.remove(index)));
  }

  /// Whether the line at [index] may leave for another band: it is no half of a pair that stays here.
  bool visualCanLeave(int index) => reportMoveKeepsPairs(
        before: [visualLines],
        after: [visualEdit.remove(index).items, [visualLines[index]]],
      );

  /// Sends the line at [index] to [band], where the host puts it.
  void visualSendTo(int index, String band) {
    if (visualCanLeave(index)) widget.onMoveToBand?.call(visualGiveAway(index), band);
  }

  /// Inserts [token] at the cursor of the active editor.
  void visualInsertToken(String token) {
    final selection = visualEditController.selection;
    final inserted = insertTokenAt(
      visualEditController.text,
      token,
      caret: selection.isValid ? selection.start : null,
    );
    visualEditController.text = inserted.text;
    visualEditController.selection =
        TextSelection.collapsed(offset: inserted.caret);
    visualCommitEditing();
    visualUpdate(() {});
  }

  Future<void> visualPickField() async {
    final markup =
        await showReportFieldPicker(context, textKeys: widget.textKeys);
    if (markup == null || !mounted) return;
    visualInsertToken(markup);
  }

  /// Groups the flat line list into render segments; a `:::` fence
  /// opens a column group, `|||` starts the next column.
  List<ReportSegment> visualSegments() {
    final segments = <ReportSegment>[];
    var i = 0;
    while (i < visualLines.length) {
      if (visualLines[i].kind == ReportLineKind.columnsFence) {
        final open = i;
        final columns = <List<int>>[[]];
        var j = i + 1;
        int? close;
        for (; j < visualLines.length; j++) {
          if (visualLines[j].kind == ReportLineKind.columnsFence) {
            close = j;
            break;
          }
          if (visualLines[j].kind == ReportLineKind.columnsSplit) {
            columns.add([]);
          } else {
            columns.last.add(j);
          }
        }
        segments.add(ReportGroupSegment(open, columns, close));
        i = close == null ? visualLines.length : close + 1;
      } else {
        segments.add(ReportLineSegment(i));
        i++;
      }
    }
    return segments;
  }

  /// Text with `{{ field }}` / `{% logic %}` rendered as TOKENS — the
  /// designer idiom for data fields. The token chrome is the ONLY
  /// deviation from print (#548): the surrounding text keeps the
  /// document's exact style, so the line's metrics stay honest.
  InlineSpan visualTokenized(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\{\{.*?\}\}|\{%.*?%\}');
    var last = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      spans.add(TextSpan(
        text: match.group(0),
        style: style.copyWith(
          color: ReportPage.chrome,
          backgroundColor: ReportPage.backdrop,
          fontFamily: 'monospace',
          fontSize: (style.fontSize ?? 10) * .85,
        ),
      ));
      last = match.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return TextSpan(style: style, children: spans);
  }

  /// One line, styled EXACTLY as `invoice_pdf.dart` prints its block
  /// (#548) — sizes, paddings, alignment and colors from [ReportPage].
  Widget visualStyledContent(ReportVisualLine line) {
    switch (line.kind) {
      case ReportLineKind.title:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text.rich(visualTokenized(line.content, ReportPage.heading)),
        );
      case ReportLineKind.section:
        return Padding(
          padding: const EdgeInsets.only(top: KitMetrics.chipInset, bottom: KitMetrics.nudge),
          child: Text.rich(visualTokenized(
              line.content.toUpperCase(), ReportPage.subheading)),
        );
      case ReportLineKind.text:
        return Text.rich(visualTokenized(line.content, ReportPage.body));
      case ReportLineKind.small:
        return Text.rich(visualTokenized(line.content, ReportPage.small));
      case ReportLineKind.row:
      case ReportLineKind.boldRow:
        final style =
            ReportPage.row(bold: line.kind == ReportLineKind.boldRow);
        final cells = line.content.split('|');
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: KitMetrics.nudge),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < cells.length; c++)
                if (c == 0) Expanded(
                        child:
                            Text.rich(visualTokenized(cells[c].trim(), style))) else Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(left: AppSpacing.md),
                          child: Text.rich(
                              visualTokenized(cells[c].trim(), style),
                              textAlign: TextAlign.right),
                        ),
                      ),
            ],
          ),
        );
      case ReportLineKind.divider:
        return Container(
            margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            height: 2,
            color: ReportPage.accent);
      case ReportLineKind.spacer:
        return Container(
          height: 8,
          alignment: Alignment.center,
          child: Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: KitMetrics.pageBreakInset),
              color: ReportPage.backdrop),
        );
      case ReportLineKind.image:
        final image = line.image;
        final loaded = ref.watch(reportImageBytesProvider(image.name));
        final bytes = loaded.value;
        // #2586 — a read that failed is not a deleted image: say why, retry.
        // #4414 kept: the notice names the picture that failed, with retry
        if (loaded.hasError) {
          return ReportImageNotice(
            name: image.name,
            error: loaded.error!,
            onRetry: () => ref.invalidate(reportImageBytesProvider(image.name)),
          );
        }
        return bytes == null
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.image_outlined,
                    size: 18, color: ReportPage.chrome),
                const SizedBox(width: AppSpacing.xs),
                Text(image.name, style: ReportPage.small),
              ])
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Align(
                  // #822 — size and alignment as the PDF draws them.
                  alignment: reportImageAlignment(image.align),
                  child: Image.memory(bytes,
                      height: image.size.height, fit: BoxFit.contain),
                ),
              );
      case ReportLineKind.logic:
        // Logic never prints — pure designer chrome, kept visually
        // OUTSIDE the document's typography.
        return Row(children: [
          const Icon(Icons.code, size: 14, color: ReportPage.chrome),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              line.content,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: ReportPage.chrome,
                  fontFamily: 'monospace',
                  fontSize: 10),
            ),
          ),
        ]);
      case ReportLineKind.columnsFence:
      case ReportLineKind.columnsSplit:
        // Boundaries render as part of the group chrome; standalone
        // (orphaned) markers show as their name.
        return Text(reportLineName(line.kind, context.l10n),
            style: const TextStyle(
                fontSize: 10, color: ReportPage.chrome));
    }
  }

  /// #822 — the image element's own controls: size and alignment,
  /// written back as `name|size|align`.
  Widget visualImageControls(int index, ReportVisualLine line) {
    final l10n = context.l10n;
    final image = line.image;
    void set({ReportImageSize? size, ReportImageAlign? align}) {
      final next = ReportImage(image.name,
          size: size ?? image.size, align: align ?? image.align);
      visualEditController.text = next.markup;
      visualMutate(() => line.content = next.markup);
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(image.name,
            style: const TextStyle(fontSize: 11, color: ReportPage.ink)),
        SegmentedButton<ReportImageSize>(
          key: ValueKey('${widget.bandKey}-image-size-$index'),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            ButtonSegment(
              value: ReportImageSize.small,
              label: Text(l10n.reportImageSizeSmall),
            ),
            ButtonSegment(
              value: ReportImageSize.medium,
              label: Text(l10n.reportImageSizeMedium),
            ),
            ButtonSegment(
              value: ReportImageSize.large,
              label: Text(l10n.reportImageSizeLarge),
            ),
          ],
          selected: {image.size},
          onSelectionChanged: (s) => set(size: s.first),
        ),
        SegmentedButton<ReportImageAlign>(
          key: ValueKey('${widget.bandKey}-image-align-$index'),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(
              value: ReportImageAlign.left,
              icon: Icon(Icons.format_align_left, size: 16),
            ),
            ButtonSegment(
              value: ReportImageAlign.center,
              icon: Icon(Icons.format_align_center, size: 16),
            ),
            ButtonSegment(
              value: ReportImageAlign.right,
              icon: Icon(Icons.format_align_right, size: 16),
            ),
          ],
          selected: {image.align},
          onSelectionChanged: (s) => set(align: s.first),
        ),
      ],
    );
  }

  /// A menu of element kinds — the insert palette (#822).
  Widget visualKindMenu({
    required Key key,
    required Widget child,
    required ValueChanged<ReportLineKind> onSelected,
    String? tooltip,
  }) {
    final l10n = context.l10n;
    return ChoiceMenuButton<ReportLineKind>(
      key: key,
      tooltip: tooltip,
      onSelected: onSelected,
      choices: () => [
        for (final kind in ReportLineKind.values)
          MenuChoice(
            key: ValueKey('${(key as ValueKey).value}-${kind.name}'),
            value: kind,
            leading: Icon(reportLineIcon(kind), size: 18),
            label: reportLineName(kind, l10n),
          ),
      ],
      // #3947 — the menu is a target of the kit's minimum size on screen,
      // however much the page it is drawn on is shrunk.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: ReportPageScale.onPage(context, KitMetrics.minTarget),
          minHeight: ReportPageScale.onPage(context, KitMetrics.minTarget),
        ),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      ),
    );
  }
}

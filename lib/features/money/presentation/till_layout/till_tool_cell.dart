// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A tool of the till's layout in its cell, or, where the cell is smaller than the tool needs (till_tool_room.dart), one
// key with its name that opens it in full size over the till. Both ways it works on the same sale and the same field.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_pay_place.dart';
import '../../domain/till_tool_room.dart';
import '../till_key_face.dart';
import 'till_layout_words.dart';

/// Draws a tool; [close] goes back to the till where the tool stands over it, and is null in a cell.
typedef TillToolBuilder = Widget Function(BuildContext context, VoidCallback? close);

/// The room of [labels] as keys of a tool beside and under each other in [width] pixels: 48 high, with [padding] at both
/// sides of the words together.
TillRoom tillLabelsRoom(BuildContext context, Iterable<String> labels, double width, {required double padding}) {
  final style = Theme.of(context).textTheme.labelLarge;
  var x = 0.0, widest = 0.0, rows = 0;
  for (final label in labels) {
    final painter = TextPainter(text: TextSpan(text: label, style: style), textScaler: MediaQuery.textScalerOf(context), textDirection: Directionality.of(context))..layout();
    final w = painter.width.ceilToDouble() + padding;
    painter.dispose();
    if (rows == 0 || x + tillToolGap + w > width) {
      rows++;
      x = w;
    } else {
      x += tillToolGap + w;
    }
    widest = math.max(widest, x);
  }
  return (width: widest, height: rows == 0 ? 0 : tillToolKeysHeight(rows, 48));
}

/// The cell of the tool [kind].
class TillToolCell extends StatelessWidget {
  const TillToolCell({super.key, required this.kind, required this.tool, this.labels, this.labelPadding = 0, this.rests = false, this.under, this.bounded = false});

  final TillWidgetKind kind;
  final TillToolBuilder tool;

  /// The words of the keys the tool is made of (the notes to hand over, the passes), where they decide its room.
  final Iterable<String>? labels;
  final double labelPadding;

  /// Whether the tool has nothing to do now: its key rests.
  final bool rests;

  /// What the key says under the tool's name, such as the number typed.
  final Widget? under;

  /// Whether the tool fills the height it is given (a list, a pad) and needs one in the sheet.
  final bool bounded;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final window = MediaQuery.sizeOf(context);
      final needs = tillToolNeeds(
        kind,
        phone: tillOnPhone(width: window.width, height: window.height),
        text: math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14),
        content: switch (labels) {
          final l? => tillLabelsRoom(context, l, box.maxWidth - 16, padding: labelPadding),
          null => (width: 0, height: 0),
        },
      );
      if (tillToolFits(needs, (width: box.maxWidth, height: box.maxHeight))) return tool(context, null);
      return SizedBox.expand(
        child: TillWordsKey(
          buttonKey: ValueKey('till-tool-${kind.wire}'),
          look: TillWordsLook.outlined,
          words: tillWidgetName(context.l10n, kind),
          under: under,
          onPressed: rests ? null : () => unawaited(_open(context)),
        ),
      );
    },
  );

  /// The tool over the till, with keys a thumb finds. On a phone held wide it takes the height of the window beside the
  /// till: a dialog there is too low for five rows of keys.
  Future<void> _open(BuildContext context) =>
      showTask<void>(context, size: TaskSize.beside, builder: (_) => TillToolSheet(kind: kind, tool: tool, bounded: bounded));
}

/// A tool of the till opened from its key: its name, and the tool with keys a thumb finds.
class TillToolSheet extends StatelessWidget {
  const TillToolSheet({super.key, required this.kind, required this.tool, this.bounded = false});

  final TillWidgetKind kind;
  final TillToolBuilder tool;

  /// Whether the tool fills the height it is given.
  final bool bounded;

  @override
  Widget build(BuildContext context) {
    final body = tool(context, () => Navigator.of(context).pop());
    return SheetShell(title: tillWidgetName(context.l10n, kind), children: [if (bounded) SizedBox(height: _height(context), child: body) else body]);
  }

  /// The height of the tool in the sheet: up to 64 for a key, and no more than the window has under the sheet's title.
  double _height(BuildContext context) {
    final media = MediaQuery.of(context);
    final free = media.size.height - media.viewInsets.bottom - media.padding.vertical - 2 * AppSpacing.xl - 56;
    if (kind == TillWidgetKind.basket) return math.max(300, free);
    final rows = kind == TillWidgetKind.calculator ? tillCalculatorKeys.rows : tillKeypadKeys.rows;
    final wide = free < 340;
    // held wide, the line and the buttons stand beside the keys: the keys alone need the height
    final least = tillToolKeysHeight(rows, 48) + 16;
    final full = tillToolKeysHeight(rows, 64) + tillToolShownHeight + 48 * math.max(1, media.textScaler.scale(14) / 14) + tillToolGap + 16;
    return wide ? math.max(least, free) : math.min(full, free);
  }
}

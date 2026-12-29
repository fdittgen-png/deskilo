// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the move of a stored item to another group changes, in its form under the group: one sentence, and on request the same
// list the sheet of a group shows. Nothing is saved by looking.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../domain/item_groups.dart';
import 'item_group_preview.dart';
import 'item_group_text.dart';

/// Asks what the move to [groupId] does and says it.
class StockItemGroupMove extends StatefulWidget {
  const StockItemGroupMove({required this.groupId, required this.ask, super.key});

  /// The group chosen; null for none.
  final String? groupId;

  /// Reads what the move would do, without doing it.
  final Future<GroupAssigned> Function(String? groupId) ask;

  @override
  State<StockItemGroupMove> createState() => _StockItemGroupMoveState();
}

/// Holds the answer for the group chosen now; a late answer for another one is left aside.
class _StockItemGroupMoveState extends State<StockItemGroupMove> {
  late Future<GroupAssigned> _answer = widget.ask(widget.groupId);
  bool _open = false;

  @override
  void didUpdateWidget(StockItemGroupMove old) {
    super.didUpdateWidget(old);
    if (old.groupId == widget.groupId) return;
    _open = false;
    _answer = widget.ask(widget.groupId);
  }

  /// Asks once more after the answer could not be read.
  void _again() => setState(() {
    _answer = widget.ask(widget.groupId);
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<GroupAssigned>(
    future: _answer,
    builder: (context, answer) {
      if (answer.connectionState != ConnectionState.done) return const SizedBox.shrink();
      if (answer.error case final error?) {
        return ReadFailureBanner(key: const ValueKey('stock-item-form-group-move-failed'), error: error, onRetry: _again);
      }
      final l10n = context.l10n, format = appFormatOf(context), style = Theme.of(context).textTheme.bodySmall;
      final rows = itemGroupShownRows(answer.requireData.rows);
      final changed = rows.where((r) => r.effect == ItemGroupEffect.changes).length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.stockItemGroupMoveChanges(changed), key: const ValueKey('stock-item-form-group-move'), style: style),
          if (_open)
            for (final r in rows)
              Text(itemGroupPreviewRowText(l10n, format, r, itemGroupParamLabel(l10n, r.parameter)), key: ValueKey('stock-item-form-group-move-${r.parameter}'), style: style)
          else if (rows.isNotEmpty)
            TextButton(
              key: const ValueKey('stock-item-form-group-move-show'),
              onPressed: () => setState(() => _open = true),
              child: Text(l10n.stockItemGroupMoveShow),
            ),
        ],
      );
    },
  );
}

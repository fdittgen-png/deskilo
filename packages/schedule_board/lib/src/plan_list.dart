// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'look.dart';
import 'plan_painter.dart';
import 'rows.dart';

/// The same plan in words, task by task: for a phone, for a screen reader and for whoever would rather read.
class PlanList<T> extends StatelessWidget {
  const PlanList({required this.board, required this.sight, super.key});

  final Board<T> board;
  final PlanSight sight;

  @override
  Widget build(BuildContext context) {
    final rows = rowsOf(board.resources), items = {for (final item in board.items) item.id: item};
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, i) => switch (rows[i]) {
        (:final resource?, group: _) when items.containsKey(resource.id) => _line(context, items[resource.id]!),
        (resource: null, :final group) => Semantics(
          header: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(group, style: Theme.of(context).textTheme.titleSmall),
          ),
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }

  Widget _line(BuildContext context, BoardItem<T> item) {
    final scheme = Theme.of(context).colorScheme, task = sight.plan.tasks[item.id]!;
    final color = task.critical ? scheme.error : BoardLook.of(context).tone(scheme, item.tone);
    return ListTile(
      leading: SizedBox.square(
        dimension: 24,
        child: sight.isMilestone(item.id)
            ? CustomPaint(painter: Diamond(color: color))
            : task.done
            ? Icon(Icons.check_rounded, color: color)
            : VerticalDivider(color: color, thickness: 4, width: 4),
      ),
      title: Text(item.title),
      subtitle: Text(board.wordsFor(context, item, titled: false)),
      onTap: board.onOpen == null ? null : () => board.onOpen!(item),
    );
  }
}

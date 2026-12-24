// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'day_head.dart';
import 'look.dart';

/// A row of a board, or the heading of a group of them when it has no resource.
typedef BoardRow = ({BoardResource? resource, String group});

/// [resources] in the order the host gave them, each group under its heading.
List<BoardRow> rowsOf(List<BoardResource> resources) {
  final rows = <BoardRow>[];
  var group = '';
  for (final resource in resources) {
    if (resource.group != group && resource.group.isNotEmpty) rows.add((resource: null, group: resource.group));
    group = resource.group;
    rows.add((resource: resource, group: group));
  }
  return rows;
}

/// The names of [rows] beside them, those within [window].
class RowNames extends StatelessWidget {
  const RowNames({required this.rows, required this.tops, required this.window, this.onTap, super.key});

  final List<BoardRow> rows;

  /// The edges of the rows.
  final List<double> tops;
  final Rect window;
  final void Function(BoardResource resource)? onTap;

  /// The width the longest of the names of [rows] needs.
  static double widthOf(BuildContext context, List<BoardRow> rows) {
    final text = Theme.of(context).textTheme;
    return [
          BoardLook.widthOf(context, text.titleSmall, [for (final row in rows) row.resource?.title ?? '']),
          BoardLook.widthOf(context, text.labelSmall, [for (final row in rows) row.resource?.detail ?? '']),
          BoardLook.widthOf(context, text.labelLarge, [for (final row in rows) row.group]),
        ].reduce(math.max) +
        24;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        for (final (i, (:resource, :group)) in rows.indexed)
          if (tops[i] < window.bottom && tops[i + 1] > window.top)
            PositionedDirectional(
              key: ValueKey((group, resource?.id)),
              start: 0,
              end: 0,
              top: tops[i],
              height: tops[i + 1] - tops[i],
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
                ),
                child: resource == null
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            group,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                      )
                    : ResourceHead(
                        resource: resource,
                        beside: true,
                        onTap: onTap == null ? null : () => onTap!(resource),
                      ),
              ),
            ),
      ],
    );
  }
}

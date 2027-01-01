// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What changed a group before, in its sheet.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/item_groups.dart';
import 'item_group_text.dart';

/// The recorded changes of a group, newest first.
class ItemGroupHistoryBlock extends StatelessWidget {
  const ItemGroupHistoryBlock({required this.port, required this.workspaceId, required this.groupId, super.key});

  final ItemGroups port;
  final String workspaceId;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return FutureBuilder<List<GroupHistoryRow>>(
      future: port.history(workspaceId, groupId: groupId),
      builder: (context, snapshot) {
        final rows = snapshot.data;
        return Column(
          key: const ValueKey('item-group-history'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.itemGroupHistory, style: Theme.of(context).textTheme.titleSmall),
            if (rows != null && rows.isEmpty) Text(l10n.itemGroupHistoryNone),
            for (final r in rows ?? const <GroupHistoryRow>[])
              Text(
                l10n.itemGroupHistoryLine(
                  itemGroupParamLabel(l10n, r.parameter),
                  itemGroupValueText(l10n, format, r.parameter, r.oldValue),
                  itemGroupValueText(l10n, format, r.parameter, r.newValue),
                  r.affected,
                ),
              ),
          ],
        );
      },
    );
  }
}

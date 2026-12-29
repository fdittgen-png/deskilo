// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The group in the form for goods: the field that chooses it, what else it gives the item, and the line under a field that
// says whether its value comes from the group.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import 'item_group_text.dart';
import 'stock_item_group_draft.dart';
import 'stock_item_group_move.dart';
import 'stock_item_uses_draft.dart';

/// Chooses the group of the item; its values go into the fields that hold none of their own.
class StockItemGroupField extends StatelessWidget {
  const StockItemGroupField({required this.uses, required this.enabled, required this.refresh, super.key});

  final StockItemUsesDraft uses;
  final bool enabled;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final group = uses.group!;
    if (group.setup.error case final error?) {
      return ReadFailureBanner(
        key: const ValueKey('stock-item-form-group-failed'),
        error: error,
        onRetry: () async {
          await uses.readGroups();
          refresh();
        },
      );
    }
    final refused = FormErrorsScope.maybeOf(context)?.errors[StockItemUsesDraft.groupField];
    final others = [
      for (final o in group.others)
        // a factor is one number: its first half speaks for both
        if (!o.parameter.endsWith('_factor_den')) l10n.labelWithValue(itemGroupParamLabel(l10n, o.parameter), itemGroupValueText(l10n, o.parameter, o.value)),
    ];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDropdownField<String?>(
          key: const ValueKey('stock-item-form-group'),
          label: l10n.taxRefGroup,
          value: group.groupId,
          items: [(null, l10n.itemGroupAssignNone), for (final g in group.groups) (g.id, g.name)],
          onChanged: !enabled
              ? null
              : (id) {
                  group.choose(id);
                  refresh();
                },
        ),
        if (refused != null) Text(refused, key: const ValueKey('stock-item-form-group-refused'), style: TextStyle(color: theme.colorScheme.error)),
        if (group.setup.move case final ask? when group.groupId != group.storedGroup) StockItemGroupMove(groupId: group.groupId, ask: ask),
        if (others.isNotEmpty) Text(l10n.stockItemGroupOnly(others.join(' · ')), key: const ValueKey('stock-item-form-group-only'), style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// "From Drinks", or "Own value" with the way back to the group's, under the field of [parameter]; nothing where the group
/// says nothing of it.
Widget? stockItemSourceLine(BuildContext context, StockItemGroupDraft group, String parameter, {required VoidCallback? refresh}) {
  final source = group.source(parameter);
  if (source == null) return null;
  final l10n = context.l10n;
  final from = source.group;
  return Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(from == null ? l10n.itemGroupOwn : l10n.itemGroupFrom(from), key: ValueKey('stock-item-source-$parameter'), style: Theme.of(context).textTheme.bodySmall),
      if (source.back && refresh != null)
        TextButton(
          key: ValueKey('stock-item-use-group-$parameter'),
          onPressed: () {
            group.useGroup(parameter);
            refresh();
          },
          child: Text(l10n.itemGroupUseGroup),
        ),
    ],
  );
}

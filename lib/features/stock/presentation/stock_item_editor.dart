// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B1) -- the stock settings of one item: what is kept, bought and
// sold, its inventory unit, its package units (a package holds
// numerator / denominator of the inventory unit) and its codes. The lists
// shown are the complete lists the save sends. The save names the revision it
// read; a stale one, a refusal with its field and reason, and a unit fixed by
// the first movement are each said, and nothing is shown saved that was not.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_reads.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import 'stock_item_settings_draft.dart';
import 'stock_unit_picker.dart';

/// Opens the editor of [itemId]; true when something was saved. [options] says whether lots are asked for, whether the
/// item is kept in stock and, when the business has item groups, the port that tells which values the item keeps of its own.
Future<bool> showStockItemEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required String itemId,
  required String itemName,
  ({bool lots, bool keep, ItemGroups? groups}) options = (lots: false, keep: false, groups: null),
}) async {
  final l10n = context.l10n;
  final config = await guardRead<StockItemConfig?>(
    domain: 'stock',
    message: 'the item could not be read for its editor',
    read: () => StockReads(commands).item(workspaceId, itemId),
    fallback: (_) {
      if (context.mounted) AppSnack.error(context, l10n.stockReadFailed);
      return null;
    },
  );
  if (config == null || !context.mounted) return false;
  final own = await _ownValues(StockReads(commands, groups: options.groups), workspaceId, itemId);
  if (!context.mounted) return false;
  final groupUnits = await _groupUnits(StockReads(commands, groups: options.groups), workspaceId, itemId);
  if (!context.mounted) return false;
  final unitCodes = await stockUnitCodes(context, workspaceId);
  if (!context.mounted) return false;
  final workspace = await ProviderScope.containerOf(context).read(currentWorkspaceProvider.future);
  if (workspace == null || !context.mounted) return false;
  final currency = workspace.currencyCode;
  final money = (currency: currency, locale: appFormatOf(context).locale);
  final editor = ItemSettingsDraft(config, groupUnits: groupUnits, workspaceId: workspaceId, unitCodes: unitCodes, lotsOn: options.lots, keepInStock: options.keep, own: own, money: money);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockEditItemTitle(itemName),
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-item-save'),
      onDispose: editor.dispose,
      validate: () => editor.validate(l10n),
      onSubmit: () => editor.save(l10n, commands, workspaceId),
      builder: editor.fields,
    ),
  );
}

/// What the item's group gives it as sale and purchase unit; nothing without groups, or when the read fails.
Future<GroupUnitDefaults> _groupUnits(StockReads reads, String workspaceId, String itemId) => guardRead(
  domain: 'stock',
  message: 'the group units of an item were not read for its editor',
  read: () => reads.groupUnits(workspaceId, itemId),
  fallback: (_) => GroupUnitDefaults.none,
);

/// The settings in which the item of a group keeps a value of its own against the group's. Without groups, or when the
/// read fails, nothing is marked: the mark is information, never a reason to keep the editor closed.
Future<Set<String>> _ownValues(StockReads reads, String workspaceId, String itemId) => guardRead(
  domain: 'stock',
  message: 'the own values of an item were not read for its editor',
  read: () => reads.ownValues(workspaceId, itemId),
  fallback: (_) => const <String>{},
);

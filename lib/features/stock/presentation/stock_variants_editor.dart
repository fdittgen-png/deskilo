// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B2) -- the variants of one item and the dimensions they vary by. A
// variant is one value of each dimension chosen (red, size M); the list shown
// is the complete list the save sends, at the item's revision read. A variant
// with stock stays in use and a combination that history names stays as
// written: the server says so, under the variant, and nothing is shown saved
// that was not. Dimensions (Colour, Size) and their values are edited beside:
// a value left out is kept, not deleted, so a variant that names it keeps its
// label.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../application/stock_reads.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_variants.dart';
import 'stock_variants_draft.dart';

/// Opens the variants of [itemId]; true when something was saved.
Future<bool> showStockVariantsEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required String itemId,
  required String itemName,
}) async {
  final l10n = context.l10n;
  final read = await guardRead<(StockItemConfig?, List<StockDimension>, List<StockVariant>)?>(
    domain: 'stock',
    message: 'the variants of an item could not be read',
    read: () async {
      final read = await StockReads(commands).variantsOf(workspaceId, itemId);
      return (read.item, read.dimensions, read.variants);
    },
    fallback: (_) {
      if (context.mounted) AppSnack.error(context, l10n.stockReadFailed);
      return null;
    },
  );
  if (read == null) return false;
  final (item, dimensions, variants) = read;
  if (item == null || !context.mounted) return false;
  final draft = VariantsDraft(commands, workspaceId, item, dimensions, variants, appFormatOf(context));
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockVariantsTitle(itemName),
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-variants-save'),
      onDispose: draft.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.save(l10n),
      builder: draft.build,
    ),
  );
}

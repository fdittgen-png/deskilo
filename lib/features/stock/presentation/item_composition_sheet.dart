// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of what an item is made of. What the server refuses stands at the line it names; when somebody else saved
// meanwhile, what was typed stays until the person asks for theirs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/stock_page.dart';
import '../domain/stock_registry.dart';
import '../providers/stock_providers.dart';
import 'item_composition_draft.dart';

export 'item_composition_draft.dart' show CompositionTarget;

/// Opens the components of [item] that [target] names; true when they were saved.
Future<bool> showItemCompositionSheet(
  BuildContext context, {
  required String workspaceId,
  required StockRegistryRow item,
  required CompositionTarget target,
  required SavedTables saves,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final items = await guardRead<List<StockItem>?>(
    domain: 'stock',
    message: 'the items could not be read for the components',
    read: () => container.read(stockItemsProvider(workspaceId).future),
    fallback: (_) => null,
  );
  if (!context.mounted) return false;
  if (items == null) {
    AppSnack.error(context, context.l10n.stockReadFailed);
    return false;
  }
  final draft = CompositionDraft(container, workspaceId, (itemId: item.itemId, unit: item.unit), target, items, appFormatOf(context), saves: saves);
  await draft.start(target.read);
  if (!context.mounted) {
    draft.dispose();
    return false;
  }
  final l10n = context.l10n;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: [l10n.itemCompositionTitle, ?target.variant?.label].join(' · '),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('item-composition-save'),
      onDispose: draft.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.save(l10n),
      refusedFields: () => draft.refused,
      remedy: () => !draft.stale
          ? null
          : (label: l10n.itemCompositionReadAgain, key: const ValueKey('item-composition-read-again'), run: () => draft.readAgain(l10n)),
      builder: draft.build,
    ),
  );
}

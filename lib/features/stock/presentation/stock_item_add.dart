// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4350 -- "Add an item" on the Stock page. An item IS a service whose stock setting is on, so an item is
// added in one of two ways: a NEW item (one sheet with its name, price, VAT, unit, barcode and home place,
// offered to whoever may manage both the services and the stock), or an EXISTING service of the business
// that is not kept in stock yet, whose stock settings open with the setting already on. With no such service the
// form for a new item opens at once: there is nothing to choose. A person who may not make one and finds none is told to add a service and is taken to its services. Nothing is written by choosing: only the
// saves write, once per sheet.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_reads.dart';
import '../domain/stock_page.dart';
import '../providers/stock_providers.dart';
import 'stock_item_editor.dart';
import 'stock_item_form_open.dart';

/// What the add dialog answers: a new item, or the service chosen.
typedef _Choice = ({bool brandNew, StockItem? service});

/// The add flow of one Stock page.
class StockItemAdd {
  const StockItemAdd(this._ref);

  final WidgetRef _ref;

  /// Chooses how to add an item and does it; true when an item was made.
  Future<bool> run(BuildContext context, String workspaceId) async {
    final l10n = context.l10n;
    final candidates = await guardRead<List<StockItem>?>(
      domain: 'stock',
      message: 'the services that may become items could not be read',
      read: () => StockReads(_ref.read(stockConfigCommandsProvider), queries: _ref.read(stockQueriesProvider)).unstocked(workspaceId),
      fallback: (_) {
        if (context.mounted) AppSnack.error(context, l10n.stockReadFailed);
        return null;
      },
    );
    if (candidates == null) return false;
    if (!context.mounted) return false;
    final held = _ref.read(myPermissionsProvider);
    final mayCreate = _ref.read(stockServiceCreatorProvider) != null && held.contains(WorkspacePermission.manageServices);
    // nothing to choose: the form for a new item opens at once
    final chosen = candidates.isEmpty && mayCreate
        ? (brandNew: true, service: null)
        : await showAppDialog<_Choice>(context: context, builder: (dialog) => _dialog(dialog, candidates, mayCreate));
    if (chosen == null || !context.mounted) return false;
    // the form for a new item says itself what it wrote
    if (chosen.brandNew) return await StockItemForms.openNew(context, _ref, workspaceId) != null;
    final saved = await _existing(context, workspaceId, chosen.service!);
    if (saved && context.mounted) unawaited(savedTo(_ref, const ['services']));
    return saved;
  }

  /// The ways to add an item, or where services are made when there is none.
  Widget _dialog(BuildContext dialog, List<StockItem> candidates, bool mayCreate) {
    final l10n = dialog.l10n;
    return SimpleDialog(
      key: const ValueKey('stock-item-add-dialog'),
      title: Text(l10n.stockItemAddTitle),
      children: [
        if (mayCreate)
          SimpleDialogOption(
            key: const ValueKey('stock-item-new'),
            onPressed: () => Navigator.of(dialog).pop((brandNew: true, service: null)),
            child: Text(l10n.stockItemNewOption),
          ),
        if (candidates.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.sm), child: Text(l10n.stockItemAddIntro)),
          for (final c in candidates)
            SimpleDialogOption(
              key: ValueKey('stock-item-candidate-${c.id}'),
              onPressed: () => Navigator.of(dialog).pop((brandNew: false, service: c)),
              child: Text(c.name),
            ),
        ] else if (!mayCreate)
          Padding(
            padding: AppSpacing.xlAll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.stockItemAddNone, key: const ValueKey('stock-item-add-none')),
                TextButton(
                  key: const ValueKey('stock-item-add-services'),
                  onPressed: () {
                    final router = GoRouter.of(dialog);
                    Navigator.of(dialog).pop();
                    unawaited(router.push('/services'));
                  },
                  child: Text(l10n.stockItemAddOpenServices),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('stock-item-add-cancel'),
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text(l10n.commonCancel),
            ),
          ),
        ),
      ],
    );
  }

  Future<bool> _existing(BuildContext context, String workspaceId, StockItem service) => showStockItemEditor(
    context,
    _ref.read(stockConfigCommandsProvider),
    workspaceId: workspaceId,
    itemId: service.id,
    itemName: service.name,
    options: (lots: _ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockLots), keep: true, groups: itemGroupsIfOn(_ref)),
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choose items on the till: opens the stock's list of what is on sale, with the way to the till's layout for whoever may
// change it.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation/routes.dart';
import '../features/money/providers/till_drawer_providers.dart' show tillDrawerProvider;
import '../features/money/providers/till_item_providers.dart';
import '../features/stock/presentation/choose_items_sheet.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The till's way to what is on sale, for whoever may change an item kept in stock: the server asks for the same right.
TillItemChooser? tillItemChooserFromStock(Ref ref) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  final held = ref.watch(myPermissionsProvider);
  if (!on.contains(WorkspaceFeature.stockManagement) || !held.contains(WorkspacePermission.manageStock)) return null;
  final laysOut = on.contains(WorkspaceFeature.counterTillLayout) && held.contains(WorkspacePermission.configureTill);
  return (context, ref, {required workspaceId, page, tillId}) => ChooseItems.open(
    context,
    ref,
    workspaceId: workspaceId,
    page: page,
    onLayout: tillId == null || !laysOut ? null : () => _openLayout(context, ref, workspaceId, tillId),
  );
}

/// Opens the layout of [tillId] over the till, which keeps its basket.
void _openLayout(BuildContext context, WidgetRef ref, String workspaceId, String tillId) {
  if (!context.mounted) return;
  final tills = ref.read(tillDrawerProvider(workspaceId)).value ?? const []; // empty-ok: only the name in the editor's title
  final name = tills.where((t) => t.id == tillId).firstOrNull?.name ?? '';
  unawaited(context.push(Routes.tillLayoutOf(tillId, name)));
}

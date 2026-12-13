// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4299 -- Places: the sites, zones, shelves and bins of the stock on a page of
// its own (`/stock/places`). The system's own places are shown, not editable; a
// person who may only look cannot add or edit one (the server asks the same).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/stock_providers.dart';
import 'stock_places_list.dart';

class StockPlacesScreen extends ConsumerWidget {
  const StockPlacesScreen({super.key, this.addFirst = false});

  /// #4350 -- the first-run link: the page opens with the editor of a new place.
  final bool addFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null) {
      // the bar and the wait for the open business, as on every stock page
      return Scaffold(
        appBar: pageBar(
          context,
          title: context.l10n.stockPlacesTitle,
          actions: [HelpDot(context.l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockPlaces)],
        ),
        body: const LoadingView(),
      );
    }
    return StockPlacesBody(
      // another business is another list, read anew
      key: ValueKey(workspaceId),
      workspaceId: workspaceId,
      addFirst: addFirst,
      canEdit: ref
          .watch(myPermissionsProvider)
          .contains(WorkspacePermission.manageStock),
      // recorder-key-exempt: a data callback, not a control
      onChanged: () => ref.invalidate(stockPlacesProvider(workspaceId)),
    );
  }
}

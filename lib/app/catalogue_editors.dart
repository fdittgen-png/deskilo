// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P3 -- the studio folds into the one catalogue: its passes and memberships are opened, added, offered again or no
// longer offered on the catalogue page, with the studio's own sheet and rules (1073, 1077); and with the catalogue on, the
// studio's products page is the catalogue filtered to what is counted in sessions. Composed here, where both features are
// visible, so neither imports the other.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../features/money/domain/use_catalogue.dart';
import '../features/money/presentation/catalogue_editor.dart';
import '../features/money/presentation/screens/use_catalogue_screen.dart';
import '../features/sessions/presentation/session_product_sheet.dart';
import '../features/sessions/presentation/session_products_screen.dart';
import '../features/sessions/presentation/session_refused_text.dart';
import '../features/sessions/providers/session_product_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider, myPermissionsProvider;

/// The studio's passes and memberships, edited on the catalogue page.
final studioCatalogueEditor = CatalogueEditor(
  owner: CatalogueOwner.studio,
  mayEdit: (ref) =>
      ref
          .watch(myPermissionsProvider)
          .contains(WorkspacePermission.manageServices) &&
      ref.watch(enabledFeaturesSyncProvider).containsAll(const [
        WorkspaceFeature.sessions,
        WorkspaceFeature.sessionPasses,
      ]),
  addLabel: (l10n) => l10n.sessionProductAdd,
  open: (context, ref, workspaceId, currency, entry) async {
    final products = await ref.read(
      sessionProductsProvider(workspaceId).future,
    );
    final product = entry == null
        ? null
        : products.where((p) => p.id == entry.id).firstOrNull;
    // an entry the studio no longer lists (removed meanwhile) opens nothing
    if (entry != null && product == null) return;
    if (!context.mounted) return;
    await SessionProductSheet.open(
      context,
      ref,
      workspaceId,
      currency,
      product,
    );
  },
  setActive: (context, ref, workspaceId, entry, {required active}) async {
    final products = await ref.read(
      sessionProductsProvider(workspaceId).future,
    );
    final product = products.where((p) => p.id == entry.id).firstOrNull;
    if (product == null) return null;
    final refusal = await ref
        .read(sessionProductCommandsProvider)
        .setActive(workspaceId, product, active: active);
    ref.invalidate(sessionProductsProvider(workspaceId));
    if (refusal == null || !context.mounted) return null;
    return sessionProductRefusalText(context.l10n, refusal);
  },
);

/// The studio's products page: the catalogue filtered to sessions while the catalogue is on, its own list otherwise.
class StudioProductsPage extends ConsumerWidget {
  const StudioProductsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.useCatalogue)
      ? UseCatalogueScreen(editor: studioCatalogueEditor, sessionsOnly: true)
      : const SessionProductsScreen();
}

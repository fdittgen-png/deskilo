// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- Master data › Passes and memberships: what the business sells to pay for its sessions. Whoever
// manages the services adds a product, changes it (the next sale takes the change; what a person holds keeps the terms it
// was sold with), and archives one no longer sold. Nothing is deleted; every rule is the server's (1073, 1077).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../providers/session_product_providers.dart';
import 'session_product_sheet.dart';
import 'session_product_words.dart';
import 'session_refused_text.dart';
import 'widgets/session_setup_grid.dart';

class SessionProductsScreen extends ConsumerWidget {
  const SessionProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return MasterListPage(
      title: l10n.sessionProductsTitle,
      intro: l10n.sessionProductsSubtitle,
      actions: [HelpDot(l10n.sessionProductsTitle, anchor: HelpAnchor.sessionProducts)],
      create: ListNew(
        key: const ValueKey('session-product-add'),
        label: l10n.sessionProductAdd,
        onPressed: workspace == null ? null : () => SessionProductSheet.open(context, ref, workspace.id, workspace.currencyCode, null),
      ),
      table: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              child: AsyncReadBody<List<SessionProduct>>.part(
                value: ref.watch(sessionProductsProvider(workspace.id)),
                onRetry: () => ref.invalidate(sessionProductsProvider(workspace.id)),
                data: (all) => _Products(workspaceId: workspace.id, currency: workspace.currencyCode, all: all),
              ),
            ),
    );
  }
}

class _Products extends ConsumerWidget {
  const _Products({required this.workspaceId, required this.currency, required this.all});

  final String workspaceId;
  final String currency;
  final List<SessionProduct> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    if (all.isEmpty) {
      return Text(l10n.sessionProductsEmpty, key: const ValueKey('session-products-none'));
    }
    Future<void> setActive(SessionProduct p, {required bool active}) async {
      final refusal = await ref.read(sessionProductCommandsProvider).setActive(workspaceId, p, active: active);
      ref.invalidate(sessionProductsProvider(workspaceId));
      if (refusal != null && context.mounted) AppSnack.error(context, sessionProductRefusalText(l10n, refusal));
    }

    String line(SessionProduct p) => l10n.sessionProductLine(
      sessionProductKindName(l10n, p.kind),
      sessionProductLineTerms(l10n, p, share: p.sharePct == null ? null : format.ratePercent(p.sharePct!)),
      format.money(p.priceMinor, currency: p.currency),
    );
    Widget card(SessionProduct p) => Card(
      key: ValueKey('session-product-${p.id}'),
      child: ListTile(
        key: ValueKey('session-product-open-${p.id}'),
        title: Text(p.name),
        // #4799 -- a product with terms this sheet does not hold is edited in the catalogue, never saved from here
        subtitle: Text(p.editableHere ? line(p) : l10n.labelWithValue(line(p), l10n.sessionProductEditedInCatalogue)),
        onTap: p.active && p.editableHere ? () => SessionProductSheet.open(context, ref, workspaceId, currency, p) : null,
        trailing: p.active
            ? IconButton(
                key: ValueKey('session-product-archive-${p.id}'),
                tooltip: l10n.sessionRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => setActive(p, active: false),
              )
            : IconButton(
                key: ValueKey('session-product-restore-${p.id}'),
                onPressed: () => setActive(p, active: true),
                tooltip: l10n.sessionRestore,
                icon: const Icon(Icons.unarchive_outlined),
              ),
      ),
    );
    final archived = [for (final p in all) if (!p.active) p];
    return SessionSetupGrid(
      active: [
        for (final p in all) if (p.active) card(p),
      ],
      retired: [
        for (final p in archived) card(p),
      ],
    );
  }
}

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
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../providers/session_product_providers.dart';
import 'session_product_sheet.dart';
import 'session_product_words.dart';

class SessionProductsScreen extends ConsumerWidget {
  const SessionProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionProductsTitle),
        actions: [HelpDot(l10n.sessionProductsTitle, anchor: HelpAnchor.sessionProducts)],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-product-add'),
              onPressed: () => SessionProductSheet.open(context, ref, workspace.id, workspace.currencyCode, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionProductAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.sessionProductsSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<SessionProduct>>.part(
                        value: ref.watch(sessionProductsProvider(workspace.id)),
                        onRetry: () => ref.invalidate(sessionProductsProvider(workspace.id)),
                        data: (all) => _Products(workspaceId: workspace.id, currency: workspace.currencyCode, all: all),
                      ),
                    ],
                  ),
                ),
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
      sessionProductTerms(
        l10n,
        kind: p.kind,
        sessions: p.sessions,
        validityDays: p.validityDays,
        quotaPeriod: p.quotaPeriod,
        quota: p.quota,
        share: p.sharePct == null ? null : format.ratePercent(p.sharePct!),
        validityRule: p.validityRule,
        validityMonths: p.validityMonths,
      ),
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
            : TextButton(
                key: ValueKey('session-product-restore-${p.id}'),
                onPressed: () => setActive(p, active: true),
                child: Text(l10n.sessionRestore),
              ),
      ),
    );
    final archived = [for (final p in all) if (!p.active) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in all) if (p.active) card(p),
        if (archived.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final p in archived) card(p),
        ],
      ],
    );
  }
}

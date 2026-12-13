// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4299 -- Stock settings: every stock parameter on one page
// (`/stock/settings`): the stock features with their switches, and the stock
// rules of the settings registry. A stock setting shown elsewhere links here
// instead of being edited twice. The switches are the Features screen's own
// (consent, conflicts and all); the rules are the registry editor's own, so a
// new `stock.*` registry row appears here without a screen of its own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/settings/settings.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/sectioned_page.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/presentation/widgets/feature_switch_list.dart';
import '../../workspace/presentation/widgets/settings_editor.dart';
import '../../workspace/providers/workspace_providers.dart';
import 'stock_scan_settings.dart';

/// The stock features, parents first.
const stockSettingsFeatures = [
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.stockLots,
  WorkspaceFeature.stockReceiving,
];

class StockSettingsScreen extends ConsumerWidget {
  const StockSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      appBar: pageBar(context, title: l10n.stockSettingsTitle, actions: [HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStock)]),
      body: workspaceId == null ? const LoadingView() : SectionedPage(
        id: 'stock-settings',
        sections: [
          if (held.contains(WorkspacePermission.manageConfiguration))
            PageSection(
              id: 'features',
              title: l10n.stockSettingsFeatures,
              children: const [
                FeatureSwitchList(
                  key: ValueKey('stock-settings-features'),
                  features: stockSettingsFeatures,
                ),
              ],
            ),
          PageSection(
            id: 'rules',
            title: l10n.stockSettingsValues,
            padded: true,
            children: [
              SettingsEditor(
                scope: SettingScope.workspace,
                workspaceId: workspaceId,
                keyPrefix: 'stock.',
                // #4655 -- each rule is offered to who holds its own right; the others say which right changes them
                canEdit: true,
                held: held,
              ),
            ],
          ),
          PageSection(
            id: 'scanner',
            title: l10n.stockScanSettingsTitle,
            description: l10n.stockScanSettingsHint,
            help: HelpDot(
              l10n.stockScanHelp,
              anchor: MoneyHelpAnchor.moneyStockScanning,
            ),
            padded: true,
            children: const [StockScanSettings()],
          ),
        ],
      ),
    );
  }
}

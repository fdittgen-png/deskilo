// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../providers/money_workspace_seam.dart';
import 'einvoice_inbox_section.dart';
import 'receiving_duty_line.dart';

/// The supplier invoices that reached the business, at the end of the e-invoicing settings or on a page of their own: the
/// line a French business without a platform reads, for whoever can choose one, then the inbox for whoever sees the
/// finances. Nothing while e-invoicing is off.
class EInvoiceInboxPart extends ConsumerWidget {
  const EInvoiceInboxPart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.einvoiceCustomerDelivery);
    final rights = ref.watch(myPermissionsProvider);
    // the line reads the platform's state, which the server tells only whoever keeps the connections
    final choosesPlatform = rights.contains(WorkspacePermission.manageIntegrations);
    final seesInbox = rights.contains(WorkspacePermission.viewFinances);
    if (workspace == null || !on || !(choosesPlatform || seesInbox)) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the distance from the settings above; a page of its own has none above it
        if (choosesPlatform) ...[
          const SizedBox(height: AppSpacing.xl),
          ReceivingDutyLine(
            countryCode: workspace.countryCode,
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
          ),
        ],
        // its own state for each business: what waits is filed for the one that is shown
        if (seesInbox) EInvoiceInboxSection(key: ValueKey('inbox-of-${workspace.id}'), workspaceId: workspace.id),
      ],
    );
  }
}

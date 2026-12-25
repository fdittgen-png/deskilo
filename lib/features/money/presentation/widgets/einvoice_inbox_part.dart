// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../providers/money_workspace_seam.dart';
import 'einvoice_inbox_section.dart';
import 'receiving_duty_line.dart';

/// The supplier invoices that reached the business, at the end of the e-invoicing settings: the line a French business
/// without a platform reads, then the inbox. Nothing while e-invoicing is off.
class EInvoiceInboxPart extends ConsumerWidget {
  const EInvoiceInboxPart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.einvoiceCustomerDelivery);
    if (workspace == null || !on) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.xl),
        ReceivingDutyLine(
          countryCode: workspace.countryCode,
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
        ),
        // its own state for each business: what waits is filed for the one that is shown
        EInvoiceInboxSection(key: ValueKey('inbox-of-${workspace.id}'), workspaceId: workspace.id),
      ],
    );
  }
}

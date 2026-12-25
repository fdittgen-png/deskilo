// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../providers/money_workspace_seam.dart';

/// The door from the accounting page to electronic invoicing, named after what the person finds behind it: the
/// platform's settings, or the received invoices alone.
class EInvoiceDoor extends StatelessWidget {
  const EInvoiceDoor({required this.settings, super.key});

  /// Whether the settings of the platform are behind it.
  final bool settings;

  /// The door for somebody with [rights] while [features] are on, as the page's address asks (money_routes.dart); an
  /// [owner] has every right. Empty for whom the page does not open.
  static List<Widget> of(Set<WorkspacePermission> rights, Set<WorkspaceFeature> features, {required bool owner}) {
    if (!features.contains(WorkspaceFeature.invoicing)) return const [];
    final settings = owner || rights.contains(WorkspacePermission.manageIntegrations);
    final inbox =
        rights.contains(WorkspacePermission.viewFinances) && features.contains(WorkspaceFeature.einvoiceCustomerDelivery);
    return [if (settings || inbox) EInvoiceDoor(settings: settings)];
  }

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('accounting-hub-einvoice'),
    leading: Icon(settings ? Icons.cloud_upload_outlined : Icons.move_to_inbox_outlined),
    title: Text(settings ? context.l10n.einvoiceConfigTitle : context.l10n.eInvoiceInboxPageTitle),
    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
    onTap: () => context.push(Routes.einvoiceConfig),
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers of whom nobody has said whether they buy as a consumer or as a professional, on What needs you. France asks
// for it with every sale a business reports, and an invoice keeps what was known when it was issued: so it is asked before
// the first invoice goes out, not when the report is refused.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceLegal;

import '../../core/jurisdiction/installed_vat_filings.dart' show eReportingCountry;
import '../../core/navigation/routes.dart';
import '../../features/money/domain/billing_customer.dart' show customersWithoutKind;
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart' show AttentionSource;
import '../../features/workspace/providers/workspace_providers.dart';

/// One line with the number of those customers, for whoever may say it: it leads to the customers, where each one's kind
/// is chosen. A business that stated one kind for all in its legal identity is not asked.
final customerKindsAttention = AttentionSource(
  id: 'customerKinds',
  feature: WorkspaceFeature.invoicing,
  permissions: const {WorkspacePermission.manageBillingCustomers, WorkspacePermission.issueInvoices},
  reads: [billingCustomersProvider],
  lines: (ref) async {
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null || workspace.countryCode.trim().toUpperCase() != eReportingCountry || !ref.mounted) return const [];
    final customers = await ref.watch(billingCustomersProvider(workspace.id).future);
    final count = customersWithoutKind(
      customers,
      usualKind: InvoiceLegal.fromJson(workspace.invoiceLegal).customerCapacity,
    ).length;
    return [
      if (count > 0)
        Attention(
          kind: AttentionKind.month,
          subject: 'customerKinds',
          action: AttentionAction.sayCustomerKinds,
          count: count,
          route: Routes.moneyCustomers,
        ),
    ];
  },
);

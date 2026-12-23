// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers with rentals to invoice on What needs you: one line that counts them as the "To do" of the invoicing page
// does. A source of its own, so that a failed read of the rentals hides none of the invoices' work.
import '../../features/money/providers/customer_rentals_providers.dart';
import '../../features/money/providers/rental_charge_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';

/// The rentals to invoice, for whoever may invoice them; the line opens the invoicing page, where each customer has a
/// button of their own.
final rentalsToInvoiceAttention = AttentionSource(
  id: 'rentals',
  feature: WorkspaceFeature.spaceRental,
  permissions: const {WorkspacePermission.manageBilling, WorkspacePermission.issueInvoices},
  reads: [rentalsToInvoiceProvider],
  lines: (ref) async {
    final customers = await ref.watch(customersWithRentalsDueProvider.future);
    return [
      if (customers.isNotEmpty)
        Attention(
          kind: AttentionKind.month,
          subject: 'invoiceRentals',
          action: AttentionAction.invoicingTodo,
          count: customers.length,
          route: '/invoices',
        ),
    ];
  },
);

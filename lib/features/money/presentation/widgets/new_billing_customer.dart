// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new billing customer made from the field that picks one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_customer_sheet.dart';

/// A field that picks a billing customer of [workspaceId], drawn by [builder] with the way to a new one: null for whoever
/// may not add one.
class WithNewBillingCustomer extends ConsumerWidget {
  const WithNewBillingCustomer({super.key, required this.workspaceId, required this.onMade, required this.builder});

  final String workspaceId;

  /// Told the customer that was made, read again with the others.
  final ValueChanged<BillingParty> onMade;
  final Widget Function(Future<void> Function()? add) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(MoneyViewData.mayManageBillingCustomers(ref) ? () => _add(context, ref) : null);

  /// Opens the form of a new customer and hands on the one it made, if any.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final before = await ref.read(billingCustomersProvider(workspaceId).future);
    final commands = ref.read(billingCustomerCommandProvider);
    final groups = await commands.groups.offered(workspaceId);
    if (!context.mounted) return;
    final gates = MoneyViewData.gates(ref);
    final saved = await showBillingCustomerSheet(
      context,
      commands: commands,
      business: (id: workspaceId, country: MoneyViewData.homeCountry(ref)),
      may: (
        // a new customer is typed here, so there is nobody to hide while filming
        change: true,
        capacity: MoneyViewData.mayIssueInvoices(ref),
        vatLookup: gates.customerLookupOn,
        paymentMethod: gates.salesOrdersOn,
        partialDelivery: gates.salesOrdersOn && gates.goodsDeliveryOn,
        groups: groups,
      ),
    );
    if (!saved || !context.mounted) return;
    ref.invalidate(billingCustomersProvider(workspaceId));
    final known = {for (final c in before) c.subjectId};
    final after = await ref.read(billingCustomersProvider(workspaceId).future);
    final made = after.where((c) => !known.contains(c.subjectId)).firstOrNull;
    if (made != null && context.mounted) onMade(made);
  }
}

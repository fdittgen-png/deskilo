// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new billing customer made from the field that picks one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_customer_sheet.dart';

/// Opens the form of a new customer of [workspaceId] and answers the one it made, read again with the others; null when
/// none was made.
Future<BillingParty?> addBillingCustomer(BuildContext context, WidgetRef ref, String workspaceId) async {
  final before = await ref.read(billingCustomersProvider(workspaceId).future);
  final commands = ref.read(billingCustomerCommandProvider);
  final groups = await commands.groups.offered(workspaceId);
  if (!context.mounted) return null;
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
  if (!saved || !context.mounted) return null;
  ref.invalidate(billingCustomersProvider(workspaceId));
  final known = {for (final c in before) c.subjectId};
  final after = await ref.read(billingCustomersProvider(workspaceId).future);
  return after.where((c) => !known.contains(c.subjectId)).firstOrNull;
}

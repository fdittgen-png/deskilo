// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens the editor of a billing customer from any page of the money: what the
// person may set there and the groups of the business are read here, so the
// customers' own page and a document's customer field open the same sheet.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/sales_policy_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_customer_sheet.dart';

/// Edits [existing], or makes a new customer of [workspaceId]; the subject id of the customer saved, null when nothing
/// was. The customer lists are read again after a save.
Future<String?> openBillingCustomerEditor(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  BillingParty? existing,
}) async {
  final commands = ref.read(billingCustomerCommandProvider);
  final canSetCapacity = MoneyViewData.mayIssueInvoices(ref);
  final groups = await commands.groups.offered(workspaceId);
  if (!context.mounted) return null;
  final gates = MoneyViewData.gates(ref);
  String? saved;
  await showBillingCustomerSheet(
    context,
    commands: commands,
    business: (id: workspaceId, country: gates.workspace?.countryCode ?? ''),
    existing: existing,
    // how the customer usually pays: only an order reads it
    may: (
      capacity: canSetCapacity,
      vatLookup: gates.customerLookupOn,
      paymentMethod: gates.salesOrdersOn,
      partialDelivery: gates.salesOrdersOn && gates.goodsDeliveryOn,
      groups: groups,
    ),
    heard: (
      // a record refused as changed or gone is read again
      onStale: () => ref.invalidate(billingCustomersProvider(workspaceId)),
      onSaved: (subjectId) => saved = subjectId,
    ),
  );
  if (saved != null && context.mounted) {
    ref
      ..invalidate(billingCustomersProvider(workspaceId))
      ..invalidate(partialDeliveryProvider);
  }
  return saved;
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new billing customer made from the field that picks one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/billing_customer.dart';
import '../../domain/business_link.dart' show NewLinkedRecord, NewLinkedRecordKind;
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_customer_sheet.dart';
import 'new_from_code.dart';

/// A field that picks a billing customer of [workspaceId], drawn by [builder] with the way to a new one: null for whoever
/// may not add one and while customers are switched off.
class WithNewBillingCustomer extends ConsumerWidget {
  const WithNewBillingCustomer({super.key, required this.workspaceId, required this.onMade, required this.builder});

  final String workspaceId;

  /// Told the customer that was made, read again with the others.
  final ValueChanged<BillingParty> onMade;
  final Widget Function(Future<void> Function()? add) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(MoneyViewData.mayAddBillingCustomer(ref) ? () => _add(context, ref) : null);

  /// Opens the form of a new customer and hands on the one it made, if any.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final before = await ref.read(billingCustomersProvider(workspaceId).future);
    final commands = ref.read(billingCustomerCommandProvider);
    final groups = await commands.groups.offered(workspaceId);
    if (!context.mounted) return;
    final gates = MoneyViewData.gates(ref);
    final byCode = NewByCode(ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.customer);
    NewLinkedRecord? linked;
    final saved = await showBillingCustomerSheet(
      context,
      commands: commands,
      business: (id: workspaceId, country: MoneyViewData.homeCountry(ref), byCode: byCode.ask),
      may: (
        // a new customer is typed here, so there is nobody to hide while filming
        change: true,
        capacity: MoneyViewData.mayIssueInvoices(ref),
        vatLookup: gates.customerLookupOn,
        paymentMethod: gates.salesOrdersOn,
        partialDelivery: gates.salesOrdersOn && gates.goodsDeliveryOn,
        groups: groups,
      ),
      heard: (onStale: (_) {}, onSaved: (_) {}, onLinked: (record) => linked = record),
    );
    if (!saved || !context.mounted) return;
    ref.invalidate(billingCustomersProvider(workspaceId));
    final known = {for (final c in before) c.subjectId};
    final after = await ref.read(billingCustomersProvider(workspaceId).future);
    // the one of a code may have been here before
    final fromCode = linked;
    final made = after
        .where((c) => fromCode == null ? !known.contains(c.subjectId) : c.subjectId == fromCode.recordId)
        .firstOrNull;
    if (fromCode != null && context.mounted) byCode.tell(context, fromCode);
    if (made != null && context.mounted) onMade(made);
  }
}

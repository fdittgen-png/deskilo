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
import 'customer_here_already.dart';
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

  /// Hands on the customer that was made, if any.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final made = await NewBillingCustomerFlow(ref, workspaceId: workspaceId).add(context);
    if (made != null && context.mounted) onMade(made);
  }
}

/// Makes a new customer of the business [workspaceId], from wherever one is needed.
class NewBillingCustomerFlow {
  const NewBillingCustomerFlow(this._ref, {required this.workspaceId});

  final WidgetRef _ref;
  final String workspaceId;

  /// Opens the form of a new customer of the business, filled in with [start] when the business is known from elsewhere, and
  /// gives the customer that was made or was here already; null when the form was left.
  Future<BillingParty?> add(BuildContext context, {BillingPartyDraft? start}) async {
    final before = await _ref.read(billingCustomersProvider(workspaceId).future);
    final commands = _ref.read(billingCustomerCommandProvider);
    final groups = await commands.groups.offered(workspaceId);
    if (!context.mounted) return null;
    final gates = MoneyViewData.gates(_ref);
    final byCode = NewByCode(_ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.customer);
    NewLinkedRecord? linked;
    final here = CustomerHereAlready(
      _ref,
      workspaceId: workspaceId,
      known: {for (final c in before) if (!c.archived) c.subjectId},
    );
    final saved = await showBillingCustomerSheet(
      context,
      commands: commands,
      from: (kept: null, start: start),
      business: (id: workspaceId, country: MoneyViewData.homeCountry(_ref), byCode: byCode.ask),
      may: (
        // a new customer is typed here, so there is nobody to hide while filming
        change: true,
        capacity: MoneyViewData.mayIssueInvoices(_ref),
        vatLookup: gates.customerLookupOn,
        paymentMethod: gates.salesOrdersOn,
        policies: gates.salesPolicies,
        groups: groups,
      ),
      heard: (onStale: (_) {}, onSaved: (_) {}, onLinked: (record) => linked = record, take: here.take),
    );
    if (!context.mounted) return null;
    final taken = saved ? null : await here.settled(context);
    if ((!saved && taken == null) || !context.mounted) return null;
    _ref.invalidate(billingCustomersProvider(workspaceId));
    final known = {for (final c in before) c.subjectId};
    final after = await _ref.read(billingCustomersProvider(workspaceId).future);
    // the one of a code may have been here before
    final fromCode = linked;
    final made = after
        .where((c) => switch (taken ?? fromCode?.recordId) {
          final id? => c.subjectId == id,
          null => !known.contains(c.subjectId),
        })
        .firstOrNull;
    if (fromCode != null && context.mounted) byCode.tell(context, fromCode);
    return made;
  }
}

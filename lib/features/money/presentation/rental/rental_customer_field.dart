// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who a place is rented to: one of the business's billing customers, or a new one, created in the billing customers' own
// form and chosen as soon as it is saved.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_customer_sheet.dart';

/// The customer [value] of a rental, chosen among those of [workspaceId] that are not archived. "New customer" is shown to
/// whoever may add one.
class RentalCustomerField extends ConsumerWidget {
  const RentalCustomerField({
    required this.workspaceId,
    required this.value,
    required this.fieldKey,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;
  final String? value;

  /// The key the form reports this field's problem under.
  final String fieldKey;
  final ValueChanged<BillingParty> onChanged;

  /// Opens the form of a new customer and chooses the one it created.
  Future<void> _add(BuildContext context, WidgetRef ref, List<BillingParty> before) async {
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
    final added = after.where((c) => !known.contains(c.subjectId)).firstOrNull;
    if (added != null && context.mounted) onChanged(added);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayAdd = MoneyViewData.mayManageBillingCustomers(ref);
    return AsyncReadBody<List<BillingParty>>.part(
      value: ref.watch(billingCustomersProvider(workspaceId)),
      onRetry: () => ref.invalidate(billingCustomersProvider(workspaceId)),
      data: (all) {
        final offered = {
          for (final c in all)
            if (!c.archived) c.subjectId: c,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdownField<String>(
              key: const ValueKey('space-rent-out-customer'),
              fieldKey: fieldKey,
              label: l10n.invoicingColCustomer,
              helper: offered.isEmpty ? l10n.billingCustomersEmpty : null,
              value: offered.containsKey(value) ? value : null,
              items: [for (final c in offered.values) (c.subjectId, customerNameText(l10n, c.displayName))],
              onChanged: (id) {
                if (offered[id] case final chosen?) onChanged(chosen);
              },
            ),
            if (mayAdd)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('space-rent-out-new-customer'),
                  icon: const Icon(Icons.person_add_outlined),
                  label: Text(l10n.spaceRentalNewCustomer),
                  onPressed: () => unawaited(_add(context, ref, all)),
                ),
              ),
          ],
        );
      },
    );
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who a place is rented to: one of the business's billing customers, or a new one, created in the billing customers' own
// form and chosen as soon as it is saved.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../widgets/new_billing_customer.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return WithNewBillingCustomer(
      workspaceId: workspaceId,
      onMade: onChanged,
      builder: (add) => AsyncReadBody<List<BillingParty>>.part(
        value: ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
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
              if (add != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('space-rent-out-new-customer'),
                    icon: const Icon(Icons.person_add_outlined),
                    label: Text(l10n.spaceRentalNewCustomer),
                    onPressed: () => unawaited(add()),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which of the customer's addresses goods go to: its own or a saved one that is not archived. A document asks it for all
// its goods, and each line of it for its own. An address is chosen, never typed: the server copies it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_address.dart';
import '../../domain/document_handover.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_address_providers.dart';
import '../../providers/recorded_billing_customers.dart';
import 'document_handover_lines.dart';

/// The choice of the customer's own address, beside the ids of the saved ones.
const _own = 'customer';

/// The choice of no address of its own, where a line may go with its document.
const _none = 'document';

/// The menu of the addresses of [subjectId]; its keys start with [keyPrefix].
class CustomerAddressMenu extends ConsumerWidget {
  const CustomerAddressMenu({
    super.key,
    required this.keyPrefix,
    required this.label,
    required this.workspaceId,
    required this.subjectId,
    required this.held,
    required this.onChanged,
    this.unsaid,
    this.noneLabel,
  });

  final String keyPrefix;
  final String label;
  final String workspaceId;
  final String subjectId;

  /// The address chosen or taken; null when there is none.
  final HandoverAddress? held;

  /// What stands under the menu while no address is held.
  final String? unsaid;

  /// The words of a choice that takes the address away; null offers none.
  final String? noneLabel;

  /// Takes the address chosen, null when it is taken away; null locks the choice.
  final ValueChanged<HandoverAddress?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customers = billingCustomersWithOneTimeProvider(workspaceId);
    final saved = customerAddressesProvider((workspaceId: workspaceId, subjectId: subjectId));
    return AsyncReadBody.part(
      value: ref.watch(customers),
      onRetry: () => ref.invalidate(customers),
      retryKey: ValueKey('$keyPrefix-customer-retry'),
      // a member of the business is no billing customer: only its own address is there to choose
      data: (all) => all.any((c) => c.subjectId == subjectId)
          ? AsyncReadBody.part(
              value: ref.watch(saved),
              onRetry: () => ref.invalidate(saved),
              retryKey: ValueKey('$keyPrefix-address-retry'),
              data: (addresses) => _menu(context, ref, addresses),
            )
          : _menu(context, ref, const []),
    );
  }

  /// The menu over [addresses], the one held kept among them when it is archived by now. While the app is filmed the
  /// addresses are named by their invented places; what is chosen stays the address itself.
  Widget _menu(BuildContext context, WidgetRef ref, List<CustomerAddress> addresses) {
    final l10n = context.l10n;
    final change = onChanged;
    final now = held;
    final heldId = now?.addressId;
    final filming = ref.watch(recordingPrivacyProvider);
    final shownOf = shownHandoverAddress(ref, subjectId: subjectId);
    final open = [
      for (final a in addresses)
        if (!a.archived)
          if (filming) recordingCustomerAddress(a) else a,
    ];
    return AppDropdownField<String>(
      key: ValueKey('$keyPrefix-address'),
      label: label,
      value: now == null ? (noneLabel == null ? null : _none) : heldId ?? _own,
      items: [
        if (noneLabel case final none?) (_none, none),
        (_own, l10n.handoverAddressCustomer),
        for (final a in open) (a.id, a.draft.label),
        if (heldId != null && !open.any((a) => a.id == heldId)) (heldId, now == null ? heldId : shownOf(now).label),
      ],
      itemKey: (id) => ValueKey('$keyPrefix-address-$id'),
      helper: now == null
          ? unsaid
          : now.taken
          ? handoverAddressText(l10n, shownOf(now))
          : null,
      onChanged: change == null
          ? null
          : (id) => switch (id) {
              null => null,
              _none => change(null),
              _own => change(const HandoverAddress()),
              _ => change(HandoverAddress(addressId: id)),
            },
    );
  }
}

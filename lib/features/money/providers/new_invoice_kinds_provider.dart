// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the choice of a new invoice is decided from: the features, the members and the customers of the open business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/state/settled_value.dart';
import '../application/new_invoice_kinds.dart';
import 'billing_customer_names.dart';
import 'billing_customer_providers.dart';
import 'money_workspace_seam.dart';

/// The kinds of a new invoice for the open business and the person signed in.
final newInvoiceKindsProvider = Provider.autoDispose<NewInvoiceKinds>((ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
  final me = ref.watch(myMemberProvider).settled?.id;
  final customers = ref.watch(billingCustomerRepositoryProvider);
  final readable = ref.watch(billingCustomersReadableProvider);
  return NewInvoiceKinds(
    itemised: featureOn(ref.watch(enabledFeatureKeysProvider), 'standaloneInvoicing', byDefault: false),
    others: workspaceId == null
        ? null
        : () async => {
            for (final m in await ref.read(workspaceMembersProvider.future))
              if (m.status == MemberStatus.active && !m.isKiosk && m.id != me) m.id,
          },
    customers: workspaceId == null || !readable ? null : () => customers.fetch(workspaceId, includeOneTime: true),
  );
});

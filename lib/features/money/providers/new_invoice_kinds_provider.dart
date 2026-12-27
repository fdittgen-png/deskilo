// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the choice of a new invoice is decided from: the features, the members and the customers of the open business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../application/new_invoice_kinds.dart';
import 'billing_customer_names.dart';
import 'billing_customer_providers.dart';
import 'invoicing_overview_providers.dart' show previousPeriodOf;
import 'money_providers.dart' show invoiceQueriesProvider;
import 'money_workspace_seam.dart';

/// The kinds of a new invoice for the open business and the person signed in.
final newInvoiceKindsProvider = Provider.autoDispose<NewInvoiceKinds>((ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
  final me = ref.watch(myMemberProvider).settled?.id;
  final customers = ref.watch(billingCustomerRepositoryProvider);
  final readable = ref.watch(billingCustomersReadableProvider);
  final queries = ref.watch(invoiceQueriesProvider);
  final (dateOf, clock) = (ref.watch(businessDateOfProvider), ref.watch(clockProvider));
  // Read once, by whoever asks first: nothing is asked of this provider after a wait, it may be gone by then.
  late final everybody = ref.read(workspaceMembersProvider.future);
  return NewInvoiceKinds(
    itemised: featureOn(ref.watch(enabledFeatureKeysProvider), 'standaloneInvoicing', byDefault: false),
    others: workspaceId == null
        ? null
        : () async => {
            for (final m in await everybody)
              if (m.status == MemberStatus.active && !m.isKiosk && m.id != me) m.id,
          },
    // asked only where no member has a month: the last month, then the running one of somebody who came and left in it
    left: workspaceId == null
        ? null
        : () async {
            if ((await everybody).every((m) => m.status != MemberStatus.exited)) return false;
            final today = dateOf(clock.now());
            for (final period in [previousPeriodOf(today), yearMonth(today.year, today.month)]) {
              final month = await queries.previewMonth(workspaceId: workspaceId, period: period, memberIds: const []);
              if (month.left.isNotEmpty) return true;
            }
            return false;
          },
    customers: workspaceId == null || !readable ? null : () => customers.fetch(workspaceId, includeOneTime: true),
  );
});

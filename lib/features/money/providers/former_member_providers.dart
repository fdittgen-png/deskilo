// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who left as a member and the customer they are or can still be.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/billing_customer.dart';
import 'billing_customer_providers.dart';
import 'money_workspace_seam.dart';

/// Whether the person may keep somebody who leaves as a customer: they manage the customers and the members, and the
/// business has customers switched on. Nobody else asks the server.
final mayKeepFormerMembersProvider = Provider<bool>((ref) {
  final rights = ref.watch(myPermissionsProvider);
  return ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers) &&
      rights.contains(WorkspacePermission.manageBillingCustomers) &&
      rights.contains(WorkspacePermission.manageMembers);
}, name: 'mayKeepFormerMembersProvider');

/// What is known of somebody who left. No silent retry: the page says a failed read and offers its own. Whoever changes a
/// customer or a member from their page calls [readFormerMembersAgain].
final formerMemberFactsProvider = FutureProvider.autoDispose
    .family<FormerMemberFacts, ({String workspaceId, String memberId})>(
      (ref, who) => ref.watch(billingCustomerRepositoryProvider).formerMemberFacts(who.workspaceId, who.memberId),
      retry: (_, _) => null,
      name: 'formerMemberFactsProvider',
    );

/// Has everything read again that says whether somebody who left is a customer of [workspaceId].
void readFormerMembersAgain(WidgetRef ref, String workspaceId) => ref
  ..invalidate(formerMemberFactsProvider)
  ..invalidate(billingCustomersProvider(workspaceId));

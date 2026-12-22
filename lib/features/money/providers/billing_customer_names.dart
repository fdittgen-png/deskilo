// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names money knows people by: what each billing customer is billed as. The
// app wires it into the shared map of member names, since a customer's member
// row carries no name of its own.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_permission.dart';
import '../domain/billing_customer.dart';
import 'billing_customer_providers.dart';
import 'money_workspace_seam.dart';

/// Whether the person may read the billing customers of the open business: the feature is on and they hold one of the
/// rights the server asks for. Nobody else asks the server.
final billingCustomersReadableProvider = Provider<bool>((ref) {
  final rights = ref.watch(myPermissionsProvider);
  return ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers) &&
      (rights.contains(WorkspacePermission.manageBillingCustomers) ||
          rights.contains(WorkspacePermission.issueInvoices) ||
          rights.contains(WorkspacePermission.viewFinances));
});

/// Subject id → what each billing customer of [workspaceId] is billed as, archived and one-time ones too; nothing for
/// whoever may not read them.
Future<Map<String, String>> billingCustomerNames(Ref ref, String workspaceId) async {
  final known = <String, String>{};
  // The customer lists stay free to go: they are read afresh each time a page opens them. Heard weakly, a list that
  // names somebody otherwise (added, renamed) has the names read again.
  void hear(AsyncValue<List<BillingParty>>? _, AsyncValue<List<BillingParty>> next) {
    if (next is! AsyncData<List<BillingParty>>) return;
    if (next.value.any((p) => p.displayName.isNotEmpty && known[p.subjectId] != p.displayName)) ref.invalidateSelf();
  }

  // the rights are those of the member's own row: before it is read nobody holds any
  await ref.read(myMemberProvider.future);
  if (!ref.mounted || !ref.watch(billingCustomersReadableProvider)) return const {};
  final read = ref.watch(billingCustomerRepositoryProvider).fetch(workspaceId, includeOneTime: true);
  for (final party in await read) {
    known[party.subjectId] = party.displayName;
  }
  if (ref.mounted) {
    ref
      ..listen(billingCustomersProvider(workspaceId), hear, weak: true)
      ..listen(billingCustomersWithOneTimeProvider(workspaceId), hear, weak: true);
  }
  return known;
}

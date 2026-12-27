// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names money knows people by: what each billing customer is billed as. The
// app wires it into the shared map of member names, since a customer's member
// row carries no name of its own.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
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

/// Subject id → what each billing customer of a business is billed as, archived and one-time ones too; nothing for
/// whoever may not read them. A source of the shared names: what they depend on is heard at once, the reader reads.
Future<Map<String, String>> Function(String workspaceId) billingCustomerNames(Ref ref) {
  // the rights are those of the member's own row: before it is read nobody holds any. They are not watched here: they
  // change while the row arrives, and a read nobody listens to never ends when what it watches changes under way.
  final member = ref.watch(myMemberProvider.future);
  final repository = ref.watch(billingCustomerRepositoryProvider);
  return (workspaceId) async {
    await member;
    if (!ref.mounted) return const {};
    // granted or taken later, the names are read again
    ref.listen(billingCustomersReadableProvider, (_, _) => ref.invalidateSelf());
    if (!ref.read(billingCustomersReadableProvider)) return const {};
    final known = {
      for (final party in await repository.fetch(workspaceId, includeOneTime: true)) party.subjectId: party.displayName,
    };
    // The customer lists stay free to go: they are read afresh each time a page opens them. Heard weakly, a list that
    // names somebody otherwise (added, renamed) has the names read again.
    void hear(AsyncValue<List<BillingParty>>? _, AsyncValue<List<BillingParty>> next) {
      if (next is! AsyncData<List<BillingParty>>) return;
      // while the app is being filmed the lists hold invented names: only somebody not known yet is news then
      final filming = ref.read(recordingPrivacyProvider);
      bool news(BillingParty p) => filming ? !known.containsKey(p.subjectId) : known[p.subjectId] != p.displayName;
      if (next.value.any((p) => p.displayName.isNotEmpty && news(p))) ref.invalidateSelf();
    }

    if (ref.mounted) {
      ref
        ..listen(billingCustomersProvider(workspaceId), hear, weak: true)
        ..listen(billingCustomersWithOneTimeProvider(workspaceId), hear, weak: true);
    }
    return known;
  };
}

/// Reads again who a payment can be given to: the members, and the customers of [workspaceId] where one is known.
void readPayersAgain(WidgetRef ref, String? workspaceId) {
  ref.invalidate(workspaceMembersProvider);
  if (workspaceId != null) ref.invalidate(billingCustomersProvider(workspaceId));
}

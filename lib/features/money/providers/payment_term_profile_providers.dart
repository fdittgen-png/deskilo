// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- the payment-term profiles of the current business, for the pickers and for the editor on the Master data page, and the
// profile a member names. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/payment_term_profile_commands.dart';
import '../data/supabase_payment_term_profile_repository.dart';
import '../domain/payment_term_profile.dart';
import 'bank_statement_providers.dart'
    show WorkspaceFeature, currentWorkspaceId, enabledFeaturesSyncProvider;
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_payment_term_profile_repository.dart'
    show InMemoryPaymentTermProfiles;

/// Whether the business keeps payment-term profiles (the feature paymentTermProfiles).
final paymentTermProfilesOnProvider = Provider<bool>(
  (ref) => ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.paymentTermProfiles),
);

/// The repository of the profiles. The Demo overrides it.
final paymentTermProfileRepositoryProvider =
    Provider<PaymentTermProfileRepository>(
      (ref) =>
          SupabasePaymentTermProfileRepository(ref.watch(moneyClientProvider)),
    );

/// Every profile of [workspaceId], active and retired, in the business's order.
final paymentTermProfilesProvider = FutureProvider.autoDispose
    .family<List<PaymentTermProfile>, String>(
      (ref, workspaceId) =>
          ref.watch(paymentTermProfileRepositoryProvider).profiles(workspaceId),
      retry: (_, _) => null,
      name: 'paymentTermProfilesProvider',
    );

/// #4522 -- the profiles a document not yet issued prints under, kept while the business is open: none while the business keeps no
/// profiles. Read (awaited) before every print, so a document is never drawn before them (`readDocumentPolicies`).
final documentPaymentTermProfilesProvider = FutureProvider<List<PaymentTermProfile>>((ref) async {
  final on = ref.watch(paymentTermProfilesOnProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (!on || workspaceId == null) return const <PaymentTermProfile>[];
  return ref.watch(paymentTermProfilesProvider(workspaceId).future);
}, name: 'documentPaymentTermProfilesProvider');

/// The profile a member names of its own; null when it follows the business's default.
final memberPaymentTermProfileProvider = FutureProvider.autoDispose
    .family<String?, ({String workspaceId, String memberId})>(
      (ref, key) => ref
          .watch(paymentTermProfileRepositoryProvider)
          .memberProfileId(key.workspaceId, key.memberId),
      retry: (_, _) => null,
      name: 'memberPaymentTermProfileProvider',
    );

/// #4862 -- what a new invoice is due under: the profile the document names, else the customer's own, else the business's
/// default, as `invoice_maturity_freeze` reads it. A document that names none and has no customer yet is due under the
/// default. Null while the business keeps no profiles, or before they are read: the registered term days stand then.
typedef InvoiceTermsKey = ({String workspaceId, String? profileId, String? memberId});

final invoiceTermsInForceProvider = Provider.autoDispose.family<PaymentTermProfile?, InvoiceTermsKey>((ref, key) {
  if (!ref.watch(paymentTermProfilesOnProvider)) return null;
  final profiles = ref.watch(paymentTermProfilesProvider(key.workspaceId)).value;
  if (profiles == null) return null;
  final member = key.memberId;
  final own = key.profileId ??
      (member == null
          ? null
          : ref.watch(memberPaymentTermProfileProvider((workspaceId: key.workspaceId, memberId: member))).value);
  return profileInForce(profiles, own) ?? profileInForce(profiles, null);
});

/// What the owner does to the profiles, and what an admin asks for a member.
final paymentTermProfileCommandsProvider = Provider<PaymentTermProfileCommands>(
  (ref) => PaymentTermProfileCommands(
    ref.watch(paymentTermProfileRepositoryProvider),
  ),
);

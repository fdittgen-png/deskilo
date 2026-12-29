// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the seller's billing customers.
import 'dart:collection' show UnmodifiableListView;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/privacy/recording_providers.dart';
import '../application/billing_access_commands.dart';
import '../application/billing_customer_commands.dart';
import '../application/billing_party_link_commands.dart';
import '../application/business_link_commands.dart';
import '../application/party_link_commands.dart';
import '../data/supabase_billing_access_repository.dart';
import '../data/supabase_billing_customer_repository.dart';
import '../data/supabase_billing_party_link_repository.dart';
import '../data/supabase_business_link_repository.dart';
import '../data/supabase_party_link_repository.dart';
import '../domain/billing_access.dart';
import '../domain/billing_customer.dart';
import '../domain/billing_party_link.dart';
import '../domain/party_link.dart';
import 'credit_providers.dart';
import 'recorded_billing_customers.dart';

// the persons known at each customer belong with the customers: whoever reads these reads those too
export 'customer_contact_providers.dart' show InMemoryCustomerContacts, customerContactRepositoryProvider;
// an invoice goes straight to the business a linked customer is: read with the links
export 'linked_invoice_providers.dart';
export 'supplier_told_providers.dart';

final billingCustomerRepositoryProvider = Provider<BillingCustomerRepository>(
  (ref) => SupabaseBillingCustomerRepository(ref.watch(moneyClientProvider)),
);

/// Creating and editing, behind the pure rules.
final billingCustomerCommandProvider = Provider<BillingCustomerCommands>(
  (ref) => BillingCustomerCommands(ref.watch(billingCustomerRepositoryProvider)),
);

/// The billing customers of one workspace. A refusal (no right, an older host)
/// stays an error the screen words; it is never read as "no customers".
///
/// No silent retry: the screen offers its own, so a refusal or a lost
/// connection is shown at once and an empty list is never guessed.
final billingCustomersProvider = FutureProvider.autoDispose
    .family<List<BillingParty>, String>(
      (ref, workspaceId) => _shownCustomers(ref, ref.watch(billingCustomerRepositoryProvider).fetch(workspaceId)),
      retry: (_, _) => null,
      name: 'billingCustomersProvider',
    );

/// The customers of [read] as a page may show them: each under its invented name while the app is being filmed.
Future<List<BillingParty>> _shownCustomers(Ref ref, Future<List<BillingParty>> read) =>
    ref.watch(recordingPrivacyProvider)
    ? read.then((all) => _InventedParties([for (final p in all) recordingBillingParty(p)]))
    : read;

/// Customers under their invented names: the list says itself that it is no list of true ones.
class _InventedParties extends UnmodifiableListView<BillingParty> {
  /// The customers of the source, already under their invented names.
  _InventedParties(super.source);
}

/// The billing customers of one workspace with its one-time customers too:
/// what names an order's customer (its list, its page, its print, its editor)
/// reads this, since an order of a customer met once names a customer no
/// picker offers. A choice of customer reads [billingCustomersProvider].
final billingCustomersWithOneTimeProvider = FutureProvider.autoDispose
    .family<List<BillingParty>, String>(
      (ref, workspaceId) {
        // read again whenever the customer list is: whoever changes a customer refreshes that list. Its future changes once
        // for each reading, where its state changes twice (asked, answered) and would have these read twice as well.
        ref.watch(billingCustomersProvider(workspaceId).future).ignore();
        return _shownCustomers(ref, ref.watch(billingCustomerRepositoryProvider).fetch(workspaceId, includeOneTime: true));
      },
      retry: (_, _) => null,
      name: 'billingCustomersWithOneTimeProvider',
    );

/// What a form may be filled from of the customers [read]: only a list that belongs to recording as it is switched now,
/// [filming] or not. While a read runs, or after it failed, the list before it is still there, and it is of the other
/// kind when recording was just switched: then the form waits, or is told that the customers cannot be read.
AsyncValue<List<BillingParty>> partiesForForm(AsyncValue<List<BillingParty>> read, {required bool filming}) {
  if (read.hasValue && (read.requireValue is _InventedParties) == filming) return read;
  return switch (read) {
    AsyncValue(isLoading: false, :final error?, :final stackTrace) => AsyncError(error, stackTrace ?? StackTrace.empty),
    _ => const AsyncLoading(),
  };
}

/// The billing customers as the server sent them, for what is no page: a printed quote or order names the true customer
/// while the app is being filmed too. With [oneTime] the customers met once are there as well.
final billingCustomersAsSentProvider = FutureProvider.autoDispose
    .family<List<BillingParty>, ({String workspaceId, bool oneTime})>(
      (ref, key) {
        final shown = key.oneTime ? billingCustomersWithOneTimeProvider(key.workspaceId) : billingCustomersProvider(key.workspaceId);
        // not filming, the pages hold the server's own words: nothing is read twice
        final read = ref.watch(shown.future);
        if (!ref.watch(recordingPrivacyProvider)) return read;
        read.ignore();
        return ref.watch(billingCustomerRepositoryProvider).fetch(key.workspaceId, includeOneTime: key.oneTime);
      },
      retry: (_, _) => null,
      name: 'billingCustomersAsSentProvider',
    );

/// #4164 B2 -- the billing-access grants (the seller's invitation, the
/// account's preview and acceptance).
final billingAccessRepositoryProvider = Provider<BillingAccessRepository>(
  (ref) => SupabaseBillingAccessRepository(ref.watch(moneyClientProvider)),
);

final billingAccessCommandProvider = Provider<BillingAccessCommands>(
  (ref) => BillingAccessCommands(ref.watch(billingAccessRepositoryProvider)),
);

/// The same grants on my personal home, whatever workspace is selected: where Me ends an access my account accepted.
final personalBillingAccessRepositoryProvider = Provider<BillingAccessRepository>(
  (ref) => SupabaseBillingAccessRepository(ref.watch(personalClientProvider)),
);

/// Ending one of my own accesses, behind the pure rules.
final personalBillingAccessCommandProvider = Provider<BillingAccessCommands>(
  (ref) => BillingAccessCommands(ref.watch(personalBillingAccessRepositoryProvider)),
);

/// #4168 -- the links of billing customers to the businesses they are (1048).
final billingPartyLinkRepositoryProvider = Provider<BillingPartyLinkRepository>(
  (ref) => SupabaseBillingPartyLinkRepository(ref.watch(moneyClientProvider)),
);

/// Asking, answering and ending a link.
final billingPartyLinkCommandProvider = Provider<BillingPartyLinkCommands>(
  (ref) => BillingPartyLinkCommands(ref.watch(billingPartyLinkRepositoryProvider)),
);

/// The seller's links of its billing customers. No silent retry: a refusal is
/// shown, never read as "no link".
final billingPartyLinksProvider = FutureProvider.autoDispose
    .family<List<BillingPartyLink>, String>(
      (ref, workspaceId) =>
          ref.watch(billingPartyLinkRepositoryProvider).linksOf(workspaceId),
      retry: (_, _) => null,
      name: 'billingPartyLinksProvider',
    );

/// The links other businesses asked of this one, for its admin.
final askedBillingPartyLinksProvider = FutureProvider.autoDispose
    .family<List<AskedBillingPartyLink>, String>(
      (ref, workspaceId) =>
          ref.watch(billingPartyLinkRepositoryProvider).askedOf(workspaceId),
      retry: (_, _) => null,
      name: 'askedBillingPartyLinksProvider',
    );

/// #4565 -- the link codes this business made for its suppliers, for its admin.
final billingPartyLinkCodesProvider = FutureProvider.autoDispose
    .family<List<BillingPartyLinkCode>, String>(
      (ref, workspaceId) =>
          ref.watch(billingPartyLinkRepositoryProvider).codesOf(workspaceId),
      retry: (_, _) => null,
      name: 'billingPartyLinkCodesProvider',
    );

/// #4690 -- the links of teachers and suppliers to the businesses they are (1108).
final partyLinkRepositoryProvider = Provider<PartyLinkRepository>(
  (ref) => SupabasePartyLinkRepository(ref.watch(moneyClientProvider)),
);

/// Asking, answering and ending a teacher's or a supplier's link.
final partyLinkCommandProvider = Provider<PartyLinkCommands>(
  (ref) => PartyLinkCommands(ref.watch(partyLinkRepositoryProvider)),
);

/// What a confirmed link gives: the other business's details, a message to it, and what is rented from it.
final businessLinkRepositoryProvider = Provider<BusinessLinkRepository>(
  (ref) => SupabaseBusinessLinkRepository(ref.watch(moneyClientProvider)),
);

/// Writing to a linked business.
final businessLinkCommandProvider = Provider<BusinessLinkCommands>(
  (ref) => BusinessLinkCommands(ref.watch(businessLinkRepositoryProvider)),
);

/// The details of the business behind a link. No silent retry: a refusal is shown, never read as "no details".
final businessCardProvider = FutureProvider.autoDispose.family<BusinessCard, String>(
  (ref, linkId) => ref.watch(businessLinkRepositoryProvider).card(linkId),
  retry: (_, _) => null,
  name: 'businessCardProvider',
);

/// What a business rents from those that hold it as a linked customer.
final linkedRentalsProvider = FutureProvider.autoDispose.family<List<LinkedRentals>, String>(
  (ref, workspaceId) => ref.watch(businessLinkRepositoryProvider).rentalsOf(workspaceId),
  retry: (_, _) => null,
  name: 'linkedRentalsProvider',
);

/// The host's links of one kind. No silent retry: a refusal is shown, never read as "no link".
final partyLinksProvider = FutureProvider.autoDispose.family<List<PartyLink>, (String, PartyLinkKind)>(
  (ref, key) => ref.watch(partyLinkRepositoryProvider).linksOf(key.$1, key.$2),
  retry: (_, _) => null,
  name: 'partyLinksProvider',
);

/// The teachers' and suppliers' links other businesses asked of this one, for its admin.
final askedPartyLinksProvider = FutureProvider.autoDispose.family<List<AskedPartyLink>, String>(
  (ref, workspaceId) => ref.watch(partyLinkRepositoryProvider).askedOf(workspaceId),
  retry: (_, _) => null,
  name: 'askedPartyLinksProvider',
);

/// #4690 step 4 -- the classes held for a host (key: the business, the host, the first and the last day), shared with
/// the business; null when the host shares nothing, which is no failed read.
final partyLinkHoursProvider = FutureProvider.autoDispose
    .family<List<TeacherHours>?, (String, String, DateTime, DateTime)>(
      (ref, key) => sharedHoursOrNone(ref.watch(partyLinkRepositoryProvider), key),
      retry: (_, _) => null,
      name: 'partyLinkHoursProvider',
    );

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../application/linked_delivery_commands.dart';
import '../data/supabase_linked_invoice_repository.dart';
import '../domain/billing_party_link.dart';
import 'billing_customer_providers.dart';
import 'credit_providers.dart';
import 'outstanding_attempts.dart';

/// Delivering issued invoices to the businesses that linked customers are.
final linkedInvoiceRepositoryProvider = Provider<LinkedInvoiceRepository>(
  (ref) => SupabaseLinkedInvoiceRepository(ref.watch(moneyClientProvider)),
);

/// Sending issued invoices to linked businesses, one after the other.
final linkedDeliveryCommandProvider = Provider<LinkedDeliveryCommands>(
  (ref) => LinkedDeliveryCommands(ref.watch(linkedInvoiceRepositoryProvider)),
);

/// The customers who were unticked when an invoice was issued whose answer did not come, by the document it was made from.
final keptUnticksProvider = outstandingAttemptsProvider<Set<String>>();

/// Where each delivered invoice of a business went and what became of it; null on a server that knows no deliveries. While
/// the app is being filmed the reason of a refusal, which the other business wrote, is a reference.
final linkedInvoiceDeliveriesProvider = FutureProvider.autoDispose.family<Map<String, LinkedInvoiceDelivery>?, String>(
  (ref, workspaceId) async {
    final filming = ref.watch(recordingPrivacyProvider);
    final read = await ref.watch(linkedInvoiceRepositoryProvider).deliveriesOf(workspaceId);
    if (!filming || read == null) return read;
    return {for (final MapEntry(:key, :value) in read.entries) key: value.withReason(recordingReference(value.refusedReason))};
  },
  retry: (_, _) => null,
  name: 'linkedInvoiceDeliveriesProvider',
);

/// The customers an invoice can go straight to, each with its confirmed links. Empty on a server that delivers nothing; an
/// error for whoever may not read the links or the deliveries.
final linkedCustomersProvider = FutureProvider.autoDispose.family<Map<String, List<BillingPartyLink>>, String>(
  (ref, workspaceId) async {
    final links = ref.watch(billingPartyLinksProvider(workspaceId).future)..ignore();
    if (await ref.watch(linkedInvoiceDeliveriesProvider(workspaceId).future) == null) return const {};
    return confirmedLinks(await links);
  },
  retry: (_, _) => null,
  name: 'linkedCustomersProvider',
);

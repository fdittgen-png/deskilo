// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the supplier e-invoice inbox.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../application/einvoice_inbox.dart';
import '../application/einvoice_originals.dart';
import '../application/einvoice_purchase_draft.dart';
import '../data/supabase_einvoice_inbox_repository.dart';
import '../data/supabase_purchase_repository.dart';
import '../domain/einvoice_inbox.dart';
import '../domain/inbound_einvoice.dart';
import 'bank_statement_providers.dart' show recordedSupplierPartiesProvider;
import 'credit_providers.dart';
import 'purchase_providers.dart';
import 'recorded_bank_lines.dart' show recordingPartyKey;
import 'recorded_inbox.dart';
import 'supplier_providers.dart' show recordedSupplierKeysProvider;

final eInvoiceInboxRepositoryProvider = Provider<EInvoiceInboxRepository>(
  (ref) => SupabaseEInvoiceInboxRepository(
    ref.watch(moneyClientProvider),
    SupabasePurchaseRepository(ref.watch(moneyClientProvider)),
  ),
);

/// Reads the originals of the received invoices for an archive of the business.
final eInvoiceOriginalsProvider = Provider<EInvoiceOriginals>(
  (ref) => EInvoiceOriginals(ref.watch(eInvoiceInboxRepositoryProvider)),
);

/// Receiving, matching and rejecting.
final eInvoiceInboxCommandProvider = Provider<EInvoiceInbox>(
  (ref) => EInvoiceInbox(ref.watch(eInvoiceInboxRepositoryProvider)),
);

/// What is in the inbox of one workspace, as the pages show it: the senders are invented while the app is filmed.
final eInvoiceInboxProvider = FutureProvider.autoDispose
    .family<List<InboxDocument>, String>(
      (ref, workspaceId) {
        final read = ref.watch(eInvoiceInboxRepositoryProvider).fetchInbox(workspaceId);
        if (!ref.watch(recordingPrivacyProvider)) return read;
        // neither of the two fails: without the suppliers every sender keeps a name of its own
        final keys = ref.watch(recordedSupplierKeysProvider(workspaceId).future);
        final parties = ref.watch(recordedSupplierPartiesProvider(workspaceId).future);
        return read.then((sent) async {
          final (by, named) = (await keys, await parties);
          return [for (final d in sent) recordingInboxDocument(d, by, named)];
        });
      },
    );

/// The inbox as the server sent it, for what is no page: a purchase drafted from an invoice carries the true one while
/// the app is being filmed too.
final eInvoiceInboxAsSentProvider = FutureProvider.autoDispose.family<List<InboxDocument>, String>((ref, workspaceId) {
  // not filming, the pages hold the server's own words: nothing is read twice
  final read = ref.watch(eInvoiceInboxProvider(workspaceId).future);
  if (!ref.watch(recordingPrivacyProvider)) return read;
  read.ignore();
  return ref.watch(eInvoiceInboxRepositoryProvider).fetchInbox(workspaceId);
});

/// Reads the filed expenses a document may be the invoice of, as the pages offer them: their notes are references while
/// the app is filmed.
final eInvoiceCandidatesProvider = Provider<Future<List<InboxCandidate>> Function(String documentId)>((ref) {
  final inbox = ref.watch(eInvoiceInboxCommandProvider);
  if (!ref.watch(recordingPrivacyProvider)) return inbox.candidates;
  return (documentId) async => [for (final c in await inbox.candidates(documentId)) recordingInboxCandidate(c)];
});

/// How a page announces an invoice it has just received for a business: its number and its sender, invented while the
/// app is filmed.
final eInvoiceReceivedProvider = Provider.autoDispose
    .family<({String number, String supplier}) Function(InboundEInvoice invoice), String>((ref, workspaceId) {
      if (!ref.watch(recordingPrivacyProvider)) return (i) => (number: i.number, supplier: i.supplierName);
      final parties = ref.watch(recordedSupplierPartiesProvider(workspaceId)).value ?? const {}; // empty-ok: a sender no supplier is known for gets an invented name of its own
      return (i) => (
        number: recordingReference(i.number),
        supplier: recordingName(recordingPartyKey(parties, i.supplierName), i.supplierName),
      );
    });

/// #5207 -- a received invoice made a purchase draft.
final eInvoicePurchaseDraftsProvider = Provider<EInvoicePurchaseDrafts>(
  (ref) => EInvoicePurchaseDrafts(ref.watch(purchaseRepositoryProvider)),
);

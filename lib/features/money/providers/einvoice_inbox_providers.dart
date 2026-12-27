// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the supplier e-invoice inbox.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/read_to_end.dart';
import '../../../core/data/server_error.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../application/einvoice_inbox.dart';
import '../application/einvoice_originals.dart';
import '../application/einvoice_purchase_draft.dart';
import '../application/linked_invoice_take_over.dart';
import '../data/supabase_einvoice_inbox_repository.dart';
import '../data/supabase_purchase_repository.dart';
import '../domain/einvoice_inbox.dart';
import '../domain/inbound_einvoice.dart';
import '../domain/purchase.dart';
import 'bank_statement_providers.dart' show recordedSupplierPartiesProvider;
import 'credit_providers.dart';
import 'money_workspace_seam.dart';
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
      name: 'eInvoiceInboxProvider',
    );

/// The inbox as the server sent it, for what is no page: a purchase drafted from an invoice carries the true one while
/// the app is being filmed too.
final eInvoiceInboxAsSentProvider = FutureProvider.autoDispose.family<List<InboxDocument>, String>((ref, workspaceId) {
  // not filming, the pages hold the server's own words: nothing is read twice
  final read = ref.watch(eInvoiceInboxProvider(workspaceId).future);
  if (!ref.watch(recordingPrivacyProvider)) return read;
  read.ignore();
  return ref.watch(eInvoiceInboxRepositoryProvider).fetchInbox(workspaceId);
}, name: 'eInvoiceInboxAsSentProvider');

/// [entry] as the pages of [workspaceId] name it: the seller and the numbers are invented while the app is filmed.
Future<LinkedInvoiceEntry> _shownEntry(Ref ref, String workspaceId, LinkedInvoiceEntry entry) async =>
    !ref.read(recordingPrivacyProvider)
    ? entry
    : recordingLinkedInvoice(
        entry,
        await ref.read(recordedSupplierKeysProvider(workspaceId).future),
        await ref.read(recordedSupplierPartiesProvider(workspaceId).future),
      );

/// Opens the delivered invoice of a business to be taken over: read anew, as it is saved and as the page names it.
final linkedInvoiceTakeOverProvider = Provider<Future<LinkedInvoiceTakeOver> Function(String workspaceId, String documentId)>(
  (ref) => (workspaceId, documentId) async {
    final inbox = ref.read(eInvoiceInboxRepositoryProvider);
    final entry = await inbox.fetchEntry(documentId);
    final shown = await _shownEntry(ref, workspaceId, entry);
    final orders = featureOn(ref.read(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false);
    return LinkedInvoiceTakeOver(
      inbox: inbox,
      workspaceId: workspaceId,
      entry: entry,
      shown: shown,
      orderId: orders ? entry.order?.id : null,
    );
  },
);

/// The invoices of linked businesses a purchase rests on whose account is to be asked about, in the order of its sources: for
/// whoever sees the finances, while the purchase is a draft or waits for its decision. Empty for every other purchase, and on a
/// server that does not know such invoices. The purchase names the invoices, so it is held until each is read.
final purchaseNewAccountsProvider = FutureProvider.autoDispose
    .family<List<LinkedInvoiceEntry>, ({String workspaceId, String purchaseId})>((ref, key) => readToEnd(ref, () async {
      final sees =
          ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases) &&
          ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewFinances);
      if (!sees) return const [];
      ref.watch(recordingPrivacyProvider);
      // the approvals name no sources, so they come from the purchase itself; handing it in changes nothing here
      final sources = await ref.watch(
        purchaseDetailProvider(key).selectAsync((d) => _isOpen(d.summary.state) ? _inboxSources(d) : ''),
      );
      final inbox = ref.read(eInvoiceInboxRepositoryProvider);
      final entries = await Future.wait([
        for (final id in sources.split(' '))
          if (id.isNotEmpty) _entryOrNone(inbox, id),
      ]);
      return [
        for (final entry in entries.nonNulls)
          if (entry.purchase?.id == key.purchaseId &&
              (entry.document.isDelivered || entry.lines.isNotEmpty) &&
              entry.accountsToAsk.isNotEmpty)
            await _shownEntry(ref, key.workspaceId, entry),
      ];
    }), name: 'purchaseNewAccountsProvider');

/// Whether a purchase in [state] is still to be decided.
bool _isOpen(PurchaseState state) => state == PurchaseState.draft || state == PurchaseState.pending;

/// The received invoices [purchase] rests on, as one text that is equal while they are the same.
String _inboxSources(PurchaseDetail purchase) => [
  for (final s in purchase.sources)
    if (s.fromInbox) s.id,
].join(' ');

/// The entry [id] of [inbox]; null where the server has no such question or does not answer it to this person.
Future<LinkedInvoiceEntry?> _entryOrNone(EInvoiceInboxRepository inbox, String id) async {
  try {
    return await inbox.fetchEntry(id);
  } catch (e, st) {
    const silent = {PgCode.pgrstFunctionNotFound, PgCode.undefinedFunction, DkCode.dkn01};
    if (silent.contains(serverErrorCode(e))) return null;
    Error.throwWithStackTrace(e, st);
  }
}

/// The delivered invoices that wait for a person of the business; none while it records no purchases. Whoever may not see the
/// finances is asked nothing: the server keeps them from them. The purchases are asked for only where an invoice was taken
/// over into one, so it is held until the invoices are there.
final waitingLinkedInvoicesProvider = FutureProvider.autoDispose.family<List<InboxDocument>, String>((ref, workspaceId) => readToEnd(ref, () async {
  final sees =
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewFinances);
  if (!sees) return const [];
  final delivered = [
    for (final d in await ref.watch(eInvoiceInboxProvider(workspaceId).future))
      if (d.isDelivered && d.status == InboxStatus.received) d,
  ];
  if (delivered.every((d) => d.purchaseId == null)) return delivered;
  final states = {for (final p in await ref.watch(purchasesProvider(workspaceId).future)) p.id: p.state};
  return [
    for (final d in delivered)
      if (linkedInvoiceWaits(d, purchaseState: states[d.purchaseId])) d,
  ];
}), name: 'waitingLinkedInvoicesProvider');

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

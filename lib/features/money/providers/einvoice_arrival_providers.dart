// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the e-invoicing platform handed over, and its way into the inbox while the inbox is open.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/einvoice_arrivals.dart';
import '../domain/einvoice_delivery.dart';
import 'einvoice_inbox_providers.dart';
import 'money_workspace_seam.dart';

/// Files arrived documents.
final eInvoiceArrivalsCommandProvider = Provider<EInvoiceArrivals>(
  (ref) => EInvoiceArrivals(ref.watch(eInvoiceInboxRepositoryProvider)),
);

/// Whether the person may work with the inbox: file what arrived, add an invoice, match or reject one. That is whoever
/// approves expenses and sees the finances, while e-invoicing is on. The server asks for the same.
final mayFileArrivedEInvoicesProvider = Provider<bool>((ref) {
  final rights = ref.watch(myPermissionsProvider);
  return rights.contains(WorkspacePermission.approveExpenses) &&
      rights.contains(WorkspacePermission.viewFinances) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.einvoiceCustomerDelivery);
});

/// The arrived documents of one business that are not in its inbox. A supplier's name may stand in a file's name, so
/// that one is invented while the app is filmed.
final eInvoiceDeliveriesProvider = FutureProvider.autoDispose.family<List<EInvoiceDelivery>, String>((
  ref,
  workspaceId,
) async {
  final filmed = ref.watch(recordingPrivacyProvider);
  final arrived = await ref.watch(eInvoiceInboxRepositoryProvider).fetchDeliveries(workspaceId);
  if (!filmed) return arrived;
  return [
    for (final d in arrived)
      EInvoiceDelivery(
        id: d.id,
        state: d.state,
        fileName: recordingReference(d.fileName),
        arrivedAt: d.arrivedAt,
        reason: d.reason,
        hasFile: d.hasFile,
      ),
  ];
}, name: 'eInvoiceDeliveriesProvider');

/// Files what waits, once each time the inbox is opened by somebody who may: the inbox watches this while it stands. What
/// came of it is read again by the lists. Without the rights nothing is tried.
final eInvoiceArrivalsFiledProvider = FutureProvider.autoDispose.family<void, String>((ref, workspaceId) async {
  if (!ref.watch(mayFileArrivedEInvoicesProvider)) return;
  final arrivals = ref.watch(eInvoiceArrivalsCommandProvider);
  // the lists are read again also when the page was left meanwhile: "What needs you" counts them
  final container = ref.container;
  try {
    if (!await arrivals.fileWaiting(workspaceId, goOn: () => ref.mounted)) return;
  } on Object catch (e, st) {
    // the list says itself that it cannot be read; here a second attempt waits for the next opening
    TraceLogger.instance.warn('money', 'arrived e-invoices were not read', error: e, stackTrace: st);
    return;
  }
  refreshArrivedEInvoices(container.invalidate, workspaceId);
}, name: 'eInvoiceArrivalsFiledProvider');

/// Whether a PDF is being uploaded into the inbox of a business right now: one at a time, and the page says so.
final eInvoiceUploadRunningProvider = NotifierProvider.autoDispose.family<EInvoiceUploadRunning, bool, String>(
  EInvoiceUploadRunning.new,
);

/// Says that an upload runs, for as long as its page stands.
class EInvoiceUploadRunning extends Notifier<bool> {
  EInvoiceUploadRunning(this.workspaceId);

  /// The business the PDF is uploaded for.
  final String workspaceId;

  @override
  bool build() => false;

  /// An upload begins.
  void start() => state = true;

  /// It has its answer. The page may be gone by then, and this with it.
  void end() {
    if (ref.mounted) state = false;
  }
}

/// Asks whether an entry of the inbox came through the platform; false where that cannot be read.
final eInvoiceArrivedByPlatformProvider = Provider<Future<bool> Function(String workspaceId, String documentId)>((ref) {
  final inbox = ref.watch(eInvoiceInboxRepositoryProvider);
  return (workspaceId, documentId) async {
    try {
      return await inbox.arrivedByPlatform(workspaceId, documentId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'where an e-invoice came from was not read', error: e, stackTrace: st);
      return false;
    }
  };
});

/// Reads the arrived documents and the inbox of a business again, through the [invalidate] of whoever changed them.
void refreshArrivedEInvoices(void Function(ProviderOrFamily provider) invalidate, String workspaceId) {
  invalidate(eInvoiceDeliveriesProvider(workspaceId));
  invalidate(eInvoiceInboxProvider(workspaceId));
}

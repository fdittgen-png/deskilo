// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2567 — suppliers.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/supplier_commands.dart';
import '../data/supabase_supplier_repository.dart';
import 'credit_providers.dart';
import 'recorded_suppliers.dart';

// #4518 -- the contacts, the roles and the terms of the suppliers are read where the suppliers are
export 'supplier_contact_providers.dart';

final supplierRepositoryProvider = Provider<SupplierRepository>(
  (ref) => SupabaseSupplierRepository(ref.watch(moneyClientProvider)),
);

/// Creating, changing, archiving and resolving.
final supplierCommandProvider = Provider<SupplierCommands>(
  (ref) => SupplierCommands(ref.watch(supplierRepositoryProvider)),
);

/// The suppliers of one workspace, archived ones included.
final suppliersProvider = FutureProvider.autoDispose
    .family<List<Supplier>, String>(
      (ref, workspaceId) => shownWithSuppliers(
        ref,
        workspaceId,
        ref.watch(supplierRepositoryProvider).fetchSuppliers(workspaceId),
        (suppliers, keys) => [for (final s in suppliers) recordingSupplier(s, keys)],
      ),
      name: 'suppliersProvider',
    );

/// What the invented name of each supplier is made from while the app is being filmed, for every record that names one:
/// an order, a bill and the supplier's own page then agree. Links that cannot be read leave
/// every supplier under its own key: the names are invented all the same, only not shared with the customers.
final recordedSupplierKeysProvider = FutureProvider.autoDispose.family<Map<String, String>, String>((ref, workspaceId) async {
  final links = ref.watch(supplierRepositoryProvider).fetchPartyMembers(workspaceId);
  try {
    return recordingSupplierKeys(await links);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'supplier links not read while filming', error: e, stackTrace: st);
    return const {};
  }
}, name: 'recordedSupplierKeysProvider');

/// [read] as a page of [workspaceId] shows it: the server's own words, and while the app is being filmed what [invent]
/// makes of them with the keys of the suppliers. A read that fails fails here with the same error.
Future<T> shownWithSuppliers<T>(Ref ref, String workspaceId, Future<T> read, T Function(T, Map<String, String>) invent) {
  if (!ref.watch(recordingPrivacyProvider)) return read;
  // after a failed read nobody waits for the keys: an error of theirs must not stand alone
  final keys = ref.watch(recordedSupplierKeysProvider(workspaceId).future)..ignore();
  return read.then((sent) async => invent(sent, await keys));
}

/// The suppliers as the server sent them, for what is no page: a printed purchase order, an accounting export and the
/// check for a supplier already there read the true ones while the app is being filmed too.
final suppliersAsSentProvider = FutureProvider.autoDispose.family<List<Supplier>, String>((ref, workspaceId) {
  // not filming, the pages hold the server's own words: nothing is read twice
  final read = ref.watch(suppliersProvider(workspaceId).future);
  if (!ref.watch(recordingPrivacyProvider)) return read;
  read.ignore();
  return ref.watch(supplierRepositoryProvider).fetchSuppliers(workspaceId);
}, name: 'suppliersAsSentProvider');

/// The country a supplier is really in, empty where none is said: the VAT of an order follows it, also while the app is being filmed
/// and the pages show an invented supplier. It carries no name.
final supplierCountryProvider = FutureProvider.autoDispose.family<String, ({String workspaceId, String supplierId})>((ref, key) async {
  final suppliers = await ref.watch(suppliersAsSentProvider(key.workspaceId).future);
  return suppliers.where((s) => s.id == key.supplierId).firstOrNull?.countryCode ?? '';
}, name: 'supplierCountryProvider');

/// Which present members and billing customers each linked supplier of a business is: one row for each of them, a row
/// without a member when the person has left.
final supplierPartyMembersProvider = FutureProvider.autoDispose.family<List<SupplierPartyMember>, String>(
  (ref, workspaceId) => ref.watch(supplierRepositoryProvider).fetchPartyMembers(workspaceId),
  name: 'supplierPartyMembersProvider',
);

/// The source records waiting for a person to pick their supplier, named by invented people while the app is filmed.
final supplierReviewsProvider = FutureProvider.autoDispose
    .family<List<SupplierReview>, String>(
      (ref, workspaceId) {
        final read = ref.watch(supplierRepositoryProvider).fetchReviews(workspaceId);
        if (!ref.watch(recordingPrivacyProvider)) return read;
        return read.then((reviews) => [for (final r in reviews) recordingSupplierReview(r)]);
      },
      name: 'supplierReviewsProvider',
    );

/// One supplier's bank-detail revisions, newest first (managers only); while the app is filmed, of the invented supplier.
final supplierBankHistoryProvider = FutureProvider.autoDispose
    .family<
      List<SupplierBankRevision>,
      ({String workspaceId, String supplierId})
    >(
      (ref, key) => shownWithSuppliers(
        ref,
        key.workspaceId,
        ref.watch(supplierRepositoryProvider).fetchBankHistory(key.workspaceId, key.supplierId),
        (history, keys) => [for (final r in history) recordingSupplierBank(r, key.supplierId, keys)],
      ),
      name: 'supplierBankHistoryProvider',
    );

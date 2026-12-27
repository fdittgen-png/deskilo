// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart' show SizedBox, ValueChanged, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/devices/device_board.dart' show TillBoardPlace;
import '../../../core/ids/request_id.dart';
import '../domain/counter_receipt_document.dart';
import '../domain/counter_till.dart';
import '../domain/till_offline.dart';
import '../domain/till_offline_queue.dart';
import '../presentation/till_session.dart';
import 'bank_statement_providers.dart' show WorkspaceFeature, enabledFeaturesSyncProvider, myPermissionsProvider;
import 'money_workspace_seam.dart' show featureAvailableIn, featureManifest; // #5229 the manifest says where a feature applies

/// #4366 -- the till's server: readiness, a priced draft and the one command that makes the sale. The app wires the
/// live one (`tillPortFromApp`); the Demo and the tests replace it.
/// #4372 -- the tag reader beside the till's scan field (the phone's NFC), handing a tag where a scanned code goes; null
/// where the till does not read tags. The app composes it (`tillTagReaderFromApp`): the reader is the stock's.
final tillTagReaderProvider = Provider<Widget Function(ValueChanged<String> onTag)?>((ref) => null);

final tillPortProvider = Provider<TillPort>((ref) => throw UnimplementedError('the till port is wired by the app'));

/// #4578 -- the studio's session products the till sells, as keys of their catalogue item named by the product: those a
/// business sells while its session passes are on (#3633). The app composes them (`tillPassKeysFromApp`): the products are
/// the sessions'. Selling one activates what the customer holds when the receipt is final; none where nothing is composed.
final tillPassKeysProvider = Provider.family<List<TillKey>, String>((ref, workspaceId) => const []);

/// #4578 -- whether a till layout may hold the studio's passes: the editor offers the tile only then (the app composes it).
final tillPassesOfferedProvider = Provider<bool>((ref) => false);

/// #4473 -- the places of the business a seat display may show (levels, rooms, desks and seats, each named by its path
/// on the plan). The app composes it from the floor plan (tillBoardPlacesFromApp); none until it does.
final tillBoardPlacesProvider = FutureProvider<List<TillBoardPlace>>((ref) async => const [], name: 'tillBoardPlacesProvider');

/// #4476 -- the till's copies of a receipt: the till port itself where it prints them, null where it does not.
final tillCopyPortProvider = Provider<TillCopyPort?>((ref) => switch (ref.watch(tillPortProvider)) {
  final TillCopyPort copies => copies,
  _ => null,
});

/// #4575 -- whom the till asks to approve a discount above the limit: the till port itself where it can, null where not.
final tillDiscountApprovalPortProvider = Provider<TillDiscountApprovalPort?>((ref) => switch (ref.watch(tillPortProvider)) {
  final TillDiscountApprovalPort approvals => approvals,
  _ => null,
});

/// #4448 -- whether the cashier holds the right to set a line's price at the till (`overrideTillPrice`); the server checks it again.
final mayOverrideTillPriceProvider = Provider<bool>((ref) => ref.watch(myPermissionsProvider).any((p) => p.wireName == 'overrideTillPrice'));

/// #4367 -- whether this person may read the purchases a paid-out names, by the server's read rule (0461: the finances
/// or the purchases to manage); null where the business keeps no purchases.
final mayReadPurchasesProvider = Provider<bool?>((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases)) return null;
  return ref.watch(myPermissionsProvider).any((p) => p.wireName == 'viewFinances' || p.wireName == 'managePurchases');
});

/// #4520 -- the stock at the till: the till port itself where it reads it, null where it does not.
final tillStockPortProvider = Provider<TillStockPort?>((ref) => switch (ref.watch(tillPortProvider)) {
  final TillStockPort stock => stock,
  _ => null,
});

/// #4520 -- the stock of the items that show it at the till, read again after each sale (the till invalidates it).
/// Empty where the till does not read it, or where the business has not asked for it (counterStockOnKeys); a read that fails is
/// the till's to say, never a quantity of 0.
final tillStockProvider = FutureProvider.autoDispose.family<Map<String, String>, String>(
  (ref, workspaceId) async => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterStockOnKeys)
      ? await ref.watch(tillStockPortProvider)?.stockOnKeys(workspaceId) ?? const {}
      : const {},
  retry: (_, _) => null,
  name: 'tillStockProvider',
);

/// #4366 -- the lots a till may sell an item from: the till port itself where it reads them, null where it does not.
final tillLotsPortProvider = Provider<TillLotsPort?>((ref) => switch (ref.watch(tillPortProvider)) {
  final TillLotsPort lots => lots,
  final TillLotsSource source => source.lotsPort,
  _ => null,
});

/// #4366 -- whether the country allows this business's till to sell, and why not when it does not. Read again when the
/// screen opens: a country's operation can move between two shifts.
final tillReadinessProvider = FutureProvider.autoDispose.family<TillReadiness, String>(
  (ref, workspaceId) => ref.watch(tillPortProvider).readiness(workspaceId),
  retry: (_, _) => null,
  name: 'tillReadinessProvider',
);

/// #4184 -- a finalized receipt as its frozen document, through the versioned reader.
final counterReceiptProvider = FutureProvider.autoDispose.family<CounterReceiptDocument, ({String workspaceId, String receiptId})>(
  (ref, key) => ref.watch(tillPortProvider).receipt(key.workspaceId, key.receiptId),
  retry: (_, _) => null,
  name: 'counterReceiptProvider',
);

/// #4366 -- one till session per business, kept for as long as the app runs: a sale whose answer was lost is still
/// there to be confirmed when the till is opened again, and a sale being made is not lost with the screen.
final tillSessionProvider = Provider.family<TillSession, String>((ref, workspaceId) {
  final session = TillSession(port: ref.read(tillPortProvider), workspaceId: workspaceId);
  ref.onDispose(session.dispose);
  return session;
});

/// #4373 -- the server side of the offline sales (`counter_offline_sync_v1`, `counter_offline_list_v1`). The app wires the live
/// one (`tillPortFromApp`'s sibling); the Demo and the tests replace it.
final tillOfflinePortProvider = Provider<TillOfflinePort>((ref) => throw UnimplementedError('the offline till port is wired by the app'));

/// #4373 -- what came in offline in a till session and needs a look: the sales the server refused (their cash stays in the
/// count) and the numbers it never received. Read from the server, never retried by itself: where the offline till is not
/// wired it has nothing to say.
final tillOfflineReviewProvider = FutureProvider.autoDispose.family<OfflineList, ({String workspaceId, String sessionId})>(
  (ref, k) => ref.watch(tillOfflinePortProvider).list(k.workspaceId, sessionId: k.sessionId),
  retry: (_, _) => null,
  name: 'tillOfflineReviewProvider',
);

/// #4373 -- where the offline state of a business's till is kept (#4938: one per till): the app wires the secure store (`tillOfflineStoreFromApp`); the
/// Demo and the tests keep it in memory.
final tillOfflineStoreFactoryProvider = Provider<OfflineStore Function(String workspaceId, String tillId)>(
  (ref) => throw UnimplementedError('the offline store is wired by the app'),
);

/// #4962 -- the member who may decide on offline data the till cannot read (repair it or drop it): whoever lays out the tills.
/// Null for anyone else, and until the app wires it (`tillOfflineDeciderFromApp`): the till then says that a manager decides.
final tillOfflineDeciderProvider = Provider<String?>((ref) => null);

/// #4373 -- the offline queue of one till of a business: its prices, its device name and the sales waiting to be sent;
/// #4938 one per till, so a business's two sites never share one.
final tillOfflineQueueProvider = Provider.family<TillOfflineQueue, ({String workspaceId, String tillId})>(
  (ref, k) => TillOfflineQueue(store: ref.read(tillOfflineStoreFactoryProvider)(k.workspaceId, k.tillId), newRequestId: newRequestId),
);

/// #4373 -- whether this business's till may go on selling for cash when the connection is lost (`counterOfflineCash` on, under
/// till sessions). Off until the app wires it from the business's features (`tillOfflineEnabledFromApp`).
final tillOfflineEnabledProvider = Provider<bool>((ref) => false);

/// #4184 -- how a counter receipt leaves the counter (`counter.document_channel`: `share`, `print` or `both`). The app wires it from
/// the business's settings (`counterDocumentChannelFromApp`); `share` stands where nothing is wired.
final counterDocumentChannelProvider = Provider.family<String, String>((ref, workspaceId) => 'share');

/// #4184 -- the editor of the counter's settings (`counter.*`), shown beside the readiness: the registry editor every setting is
/// changed in. The app wires it (`counterSettingsEditorFromApp`), so the money feature does not import the workspace.
/// #5229 -- [hidden] are the settings that do not apply to the business's country ([counterSettingsNotFor]).
final counterSettingsEditorProvider =
    Provider<Widget Function(String workspaceId, Set<String> hidden)>((ref) => (_, _) => const SizedBox.shrink());

/// #5229 -- the counter's settings that belong to a feature a country's law asks for: the TSE's outage cutoff to the
/// German TSE, the journal's fiscal year to the French journal. Where they apply is the feature's own `availableIn` in
/// the feature manifest, never a country typed here.
const _counterSettingFeatures = {
  'counter.tse_outage_cutoff_hours': WorkspaceFeature.counterTseDe,
  'counter.fiscal_year_start_month': WorkspaceFeature.counterIscaFr,
};

/// #5229 -- the counter's settings whose feature [country] does not offer: not shown to its business. A country not
/// yet read hides nothing.
Set<String> counterSettingsNotFor(String? country) => {
  for (final MapEntry(:key, :value) in _counterSettingFeatures.entries)
    if (!featureAvailableIn(featureManifest[value]?.availableIn, country)) key,
};

/// #4583 -- the members a counter sale may be made to, by name: what the till's customer picker offers. The app wires them
/// from the business's members (`tillCustomersFromApp`); nobody stands where nothing is wired.
final tillCustomersProvider = Provider.family<AsyncValue<List<TillCustomer>>, String>((ref, workspaceId) => const AsyncData([]));

/// #4583 -- whether the business names a customer on every counter sale (`counter.customerless_sales` = `refused`): the till
/// says so before the sale is made. The app wires it (`counterCustomerRequiredFromApp`); not required where nothing is wired.
final counterCustomerRequiredProvider = Provider.family<bool, String>((ref, workspaceId) => false);

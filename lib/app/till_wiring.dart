// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till talks to the open workspace's server. Composed here, where both features are, so the money feature
// does not import the workspace for it.
import 'package:flutter/widgets.dart' show Key, ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData, AsyncError, AsyncLoading, Consumer, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/app_info.dart' show appVersionProvider;
import '../core/backend/auth_secret_store.dart';
import '../core/devices/connected_boards_provider.dart';
import '../core/devices/data/supabase_device_boards.dart';
import '../core/devices/usb_hosted_boards.dart';
import '../core/devices/usb_link_host.dart';
import '../core/devices/usb_recovery_waits.dart';
import '../core/devices/usb_serial.dart';
import '../core/settings/settings.dart' show SettingScope;
import '../core/state/settled_value.dart';
import '../core/text/collation.dart' show compareNames;
import '../core/time/clock.dart';
import '../features/money/data/secure_offline_store.dart';
import '../features/money/data/supabase_counter_book.dart';
import '../features/money/data/supabase_counter_hanging.dart';
import '../features/money/data/supabase_counter_offline.dart';
import '../features/money/data/supabase_counter_till.dart';
import '../features/money/data/supabase_dsfinvk.dart';
import '../features/money/data/supabase_till_commissioning.dart';
import '../features/money/data/supabase_till_drawer.dart';
import '../features/money/data/supabase_till_invoice_payment.dart';
import '../features/money/data/supabase_till_journal.dart';
import '../features/money/data/supabase_till_layouts.dart';
import '../features/money/data/supabase_till_second_person.dart';
import '../features/money/data/supabase_tse_connection.dart';
import '../features/money/domain/billing_customer.dart' show BillingParty;
import '../features/money/domain/counter_till.dart' show TillCustomer, TillKey;
import '../features/money/domain/till_drawer.dart';
import '../features/money/providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../features/money/providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../features/money/providers/counter_book_providers.dart';
import '../features/money/providers/counter_hanging_providers.dart';
import '../features/money/providers/money_providers.dart' show servicesProvider;
import '../features/money/providers/till_drawer_providers.dart';
import '../features/money/providers/till_invoice_payment_providers.dart';
import '../features/money/providers/till_journal_providers.dart';
import '../features/money/providers/till_layout_providers.dart';
import '../features/money/providers/till_printer_providers.dart';
import '../features/money/providers/till_providers.dart';
import '../features/money/providers/till_second_person_providers.dart';
import '../features/money/providers/usb_link_providers.dart';
import '../features/money/providers/use_catalogue_providers.dart' show useCatalogueProvider;
import '../features/sessions/providers/session_product_providers.dart' show sessionProductsProvider;
import '../features/stock/presentation/stock_nfc_button.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/own_records.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/settings_editor.dart';
import '../features/workspace/providers/active_workspace_providers.dart' show activeWorkspaceIdProvider;
import '../features/workspace/providers/operation_context_providers.dart';
import '../features/workspace/providers/settings_providers.dart';
import '../features/workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider, memberNamesProvider, myMemberProvider, myPermissionsProvider, sitesProvider, workspaceMembersProvider;

/// Whether the tills of [workspaceId] may hold sales for the signing service: the one rule of the close and of an emptied
/// basket, asked each time. A business not read, or another one than the till's, says nothing: it may sign.
bool _signsSales(Ref ref, String workspaceId) {
  final business = ref.read(currentWorkspaceProvider).settled;
  return business == null || business.id != workspaceId || germanSigningIn(business.countryCode);
}

/// Puts the live till in a scope's overrides (main.dart).
final Override tillPortFromApp = tillPortProvider.overrideWith(
  (ref) => SupabaseCounterTill(
    ref.watch(selectedWorkspaceClientProvider),
    release: () => ref.read(appVersionProvider.future),
    signsSales: (workspaceId) => _signsSales(ref, workspaceId),
  ),
);

/// #4367 -- the live cash drawer of the till, in the same scope.
final Override tillDrawerPortFromApp = tillDrawerPortProvider.overrideWith(
  (ref) => SupabaseTillDrawer(
    ref.watch(selectedWorkspaceClientProvider),
    release: () => ref.read(appVersionProvider.future),
    signsSales: (workspaceId) => _signsSales(ref, workspaceId),
  ),
);

/// #4371 -- the French till journal's closes and archives, in the same scope.
final Override tillJournalPortFromApp = tillJournalPortProvider.overrideWith(
  (ref) => SupabaseTillJournal(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4372 -- the till reads tags with the phone's NFC where the business asked for it and uses tags.
final Override tillTagReaderFromApp = tillTagReaderProvider.overrideWith((ref) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  if (!on.contains(WorkspaceFeature.counterTagSales) || !on.contains(WorkspaceFeature.stockTags)) return null;
  return (onTag) => StockNfcButton(key: const ValueKey('till-nfc'), onUid: onTag);
});

/// #4369 -- the business's TSE connection, on the same server.
final Override tseConnectionPortFromApp = tseConnectionPortProvider.overrideWith(
  (ref) => SupabaseTseConnection(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4370 -- the DSFinV-K export and the registration facts, on the same server.
final Override dsfinvkPortFromApp = dsfinvkPortProvider.overrideWith((ref) => SupabaseDsfinvk(ref.watch(selectedWorkspaceClientProvider)));

/// #4932 -- the owner's commissioning acts, on the same server.
final Override tillCommissioningPortFromApp = tillCommissioningPortProvider.overrideWith(
  (ref) => SupabaseTillCommissioning(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4373 -- the offline sales go to the same server.
final Override tillOfflinePortFromApp = tillOfflinePortProvider.overrideWith(
  (ref) => SupabaseCounterOffline(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4367 -- the business runs till sessions when its feature is on.
final Override tillSessionsFromApp = tillSessionsEnabledProvider.overrideWith(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTillSessions),
);

/// The bills paid from the drawer: the business runs till sessions and keeps purchases, and the person records outgoing
/// payments.
final Override tillBillsOfferedFromApp = tillBillsOfferedProvider.overrideWith(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.recordOutgoingPayments) &&
      ref.watch(enabledFeaturesSyncProvider).containsAll({WorkspaceFeature.counterTillSessions, WorkspaceFeature.purchases}),
);

/// #4629 -- who keeps the cash reasons: the right to set up the till, where the business keeps its own reasons.
final Override cashReasonsEditableFromApp = cashReasonsEditableProvider.overrideWith(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.configureTill) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterCashReasons),
);

/// The sites of the open business and its day, for the account of a cash reason.
final Override cashReasonIssuersFromApp = cashReasonIssuersProvider.overrideWith(
  (ref) => () async {
    final day = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    final sites = await ref.read(sitesProvider.future);
    return (issuers: [for (final s in sites) (id: s.id, name: s.name)], today: DateTime(day.year, day.month, day.day));
  },
);

/// Who sets the account of a cash reason: who sets the other accounts of the books, where the business keeps books.
final Override cashReasonAccountsEditableFromApp = cashReasonAccountsEditableProvider.overrideWith(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.accountingBook),
);

/// A till is given its selling place where the business keeps goods.
final Override tillSellingPlaceFromApp = tillSellingPlaceOfferedProvider.overrideWith(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement),
);

/// The passes at the till: each active session product, carnet or day package the business sells as a till catalogue item,
/// named by the pass and priced as its item, whether the item is kept in stock or not. Selling one hands the customer what
/// they hold when the receipt is final; the server refuses a pass sold without a customer.
final Override tillPassKeysFromApp = tillPassKeysProvider.overrideWith((ref, workspaceId) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  final classes = on.contains(WorkspaceFeature.sessionPasses), catalogue = on.contains(WorkspaceFeature.useCatalogue);
  if (!classes && !catalogue) return const [];
  // Kept while a re-read fails, as the till's prices (till_route.dart), and only the items of this business.
  final items = {
    for (final s in [...?ref.watch(servicesProvider).value])
      if (s.workspaceId == workspaceId) s.id: s,
  };
  final named = [
    if (classes)
      for (final p in [...?ref.watch(sessionProductsProvider(workspaceId)).value])
        if (p.active) (itemId: p.catalogueItemId, name: p.name),
    // the class passes stand in the use catalogue too: only the carnets and the day packages are taken from it
    if (catalogue)
      for (final e in [...?ref.watch(useCatalogueProvider(workspaceId)).value])
        if (e.active && e.takesTillKey) (itemId: e.catalogueItemId, name: e.name),
  ];
  return [
    for (final n in named)
      if (n.itemId case final itemId? when items[itemId]?.active ?? false)
        TillKey(id: itemId, name: n.name, unit: '', grossMinor: items[itemId]!.priceCents),
  ];
});

/// A till layout may hold the passes while the session passes or the use catalogue are on.
final Override tillPassesOfferedFromApp = tillPassesOfferedProvider.overrideWith(
  (ref) => ref.watch(enabledFeaturesSyncProvider).any(const {WorkspaceFeature.sessionPasses, WorkspaceFeature.useCatalogue}.contains),
);

/// #4367 -- how this business counts its drawer, read from its settings (the registry default stands where it set nothing).
final Override drawerSettingsFromApp = drawerSettingsProvider.overrideWith((ref) async {
  final settings = await ref.watch(currentSettingsProvider.future);
  return DrawerSettings(
    blindCount: settings.read<bool>('counter.blind_count'),
    byDenomination: settings.read<bool>('counter.count_by_denomination'),
    paidOutLimitMinor: settings.read<int>('counter.paid_out_limit_minor'),
  );
});

/// #4373 -- the offline state of a till is kept in the app's secure store, one entry per business (#4960: and per installation,
/// the host of the server the business is on; #4938: and per till).
final Override tillOfflineStoreFromApp = tillOfflineStoreFactoryProvider.overrideWith(
  (ref) => (workspaceId, tillId) => SecureOfflineStore(
    const PlatformAuthSecretStore(),
    workspaceId: workspaceId,
    tillId: tillId,
    installation: Uri.parse(ref.read(selectedWorkspaceClientProvider).rest.url).host,
  ),
);

/// #4373 -- the till sells offline when the business runs till sessions and has the offline feature on.
final Override tillOfflineEnabledFromApp = tillOfflineEnabledProvider.overrideWith((ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  return features.contains(WorkspaceFeature.counterTillSessions) && features.contains(WorkspaceFeature.counterOfflineCash);
});

/// #4184 -- how the business's counter receipts leave the counter, read from its settings (`counter.document_channel`).
final Override counterDocumentChannelFromApp = counterDocumentChannelProvider.overrideWith((ref, workspaceId) {
  final value = ref.watch(settingsSetProvider(workspaceId)).value?.effective['counter.document_channel'];
  return value is String ? value : 'share';
});

/// The people of the business the till names, by name, sorted as names sort. Who left stays among them for the receipts they
/// already have, and is offered for a new sale only while they are a customer.
final Override tillCustomersFromApp = tillCustomersProvider.overrideWith((ref, workspaceId) {
  final names = ref.watch(memberNamesProvider);
  final members = ref.watch(workspaceMembersProvider).settled ?? const <Member>[]; // empty-ok: until then all are offered
  final joined = members.joinedRecords;
  final left = {
    for (final m in members)
      if (m.status == MemberStatus.exited) m.id,
  };
  final read = left.isNotEmpty && ref.watch(billingCustomersReadableProvider);
  final former = {
    if (read)
      for (final c in ref.watch(billingCustomersProvider(workspaceId)).settled ?? const <BillingParty>[]) // empty-ok: offered once read
        if (c.formerMember && !c.archived) c.subjectId: c,
  };
  return switch (names) {
    AsyncData(value: final Map<String, String> byId) => AsyncData(
      [
        for (final MapEntry(key: id, value: name) in byId.entries)
          TillCustomer(
            id: id,
            name: name,
            offered: !joined.isJoined(id) && (!left.contains(id) || former.containsKey(id)),
            wasMember: former[id]?.wasMember,
          ),
      ]..sort((a, b) => compareNames(a.name, b.name)),
    ),
    // #4414 kept: the members' read failing is handed on as it is; the picker then offers nobody but "No customer"
    AsyncError(:final error, :final stackTrace) => AsyncError(error, stackTrace),
    _ => const AsyncLoading(),
  };
});

/// #4583 -- whether the business names a customer on every counter sale, read from its settings (`counter.customerless_sales`).
final Override counterCustomerRequiredFromApp = counterCustomerRequiredProvider.overrideWith(
  (ref, workspaceId) => ref.watch(settingsSetProvider(workspaceId)).value?.effective['counter.customerless_sales'] == 'refused',
);

/// Whether the business takes meal vouchers, read from its settings (`counter.meal_vouchers`).
final Override counterMealVouchersFromApp = counterMealVouchersProvider.overrideWith(
  (ref, workspaceId) => ref.watch(settingsSetProvider(workspaceId)).value?.effective['counter.meal_vouchers'] == true,
);

/// #4184 -- the counter's settings are edited in the registry editor, by whoever may change the workspace's settings.
final Override counterSettingsEditorFromApp = counterSettingsEditorProvider.overrideWithValue(
  (workspaceId, hidden) => Consumer(
    builder: (context, ref, _) => SettingsEditor(
      key: const Key('counter-readiness-settings'),
      scope: SettingScope.workspace,
      workspaceId: workspaceId,
      keyPrefix: 'counter.',
      hiddenKeys: hidden, // #5229 another country's settings
      canEdit: ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings),
      // #5229 -- each setting is offered to change only to who holds its own right, as the server asks
      held: ref.watch(myPermissionsProvider),
    ),
  ),
);

/// #4185 -- the counter's book (its receipts, corrections, refunds, returns and card answers) on the same server.
/// #4448 -- till layouts on, and who may lay them out: from the business's features and the person's rights.
/// #4368 -- the business the till prints for.
final Override tillBusinessFromApp = tillBusinessProvider.overrideWith((ref) {
  final w = ref.watch(currentWorkspaceProvider).value;
  return (id: w?.id ?? '', name: w?.name ?? '');
});

/// #4368 -- the receipt printer on: from the business's features.
final Override tillPrinterOnFromApp = tillPrinterOnProvider.overrideWith(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterReceiptPrinter),
);
final Override tillLayoutsOnFromApp = tillLayoutsOnProvider.overrideWith(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTillLayout),
);
final Override mayLayOutTillsFromApp = mayLayOutTillsProvider.overrideWith(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTillLayout) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.configureTill),
);

/// #4962 -- who may repair or drop offline data the till cannot read: a member who lays out the tills, named by their id.
final Override tillOfflineDeciderFromApp = tillOfflineDeciderProvider.overrideWith(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.configureTill) ? ref.watch(myMemberProvider).value?.id : null,
);

/// #4454 -- Settings › Devices acts for the open business; its owner is offered the board commands.
final Override deviceScopeFromApp = deviceScopeProvider.overrideWith(
  (ref) => (
    workspaceId: ref.watch(activeWorkspaceIdProvider).value,
    owner: ref.watch(myMemberProvider).value?.isOwner ?? false,
  ),
);

/// #4454 -- the till boards on the same server.
final Override tillBoardPortFromApp = tillBoardPortProvider.overrideWith((ref) => SupabaseTillBoards(ref.watch(selectedWorkspaceClientProvider)));

/// #4906 -- this computer hosts boards on its cables: its serial ports, its way to the installation, and the installation
/// the app is signed in to as the only place a board's stream may go. #5125 -- it finds its boards again by itself.
final Override usbLinkHostFromApp = usbLinkHostProvider.overrideWith((ref) {
  final host = UsbLinkHost(
    ports: usbSerialPorts(),
    connect: usbLinkConnect(),
    installationHost: () => Uri.parse(ref.read(selectedWorkspaceClientProvider).rest.url).host,
    // #5125 -- the boards it hosted are looked for again when the app starts, within this device's search limits
    hosted: const SharedHostedBoardsStore(),
    recovery: () => ref.read(recoveryWaitsProvider.future),
  );
  ref.onDispose(host.dispose);
  return host;
});

/// #4448 -- the till layouts on the same server.
final Override tillLayoutPortFromApp = tillLayoutPortProvider.overrideWith((ref) => SupabaseTillLayouts(ref.watch(selectedWorkspaceClientProvider)));

/// #4970 -- the till takes the payment of an invoice on the same server.
final Override tillInvoicePaymentFromApp = tillInvoicePaymentPortProvider.overrideWith(
  (ref) => SupabaseTillInvoicePayment(ref.watch(selectedWorkspaceClientProvider)),
);

/// The till asks a second person on the same server.
final Override tillSecondPersonFromApp = tillSecondPersonPortProvider.overrideWith(
  (ref) => SupabaseTillSecondPerson(ref.watch(selectedWorkspaceClientProvider)),
);

/// The paid sales without a receipt on the same server.
final Override counterHangingPortFromApp = counterHangingPortProvider.overrideWith(
  (ref) => SupabaseCounterHanging(ref.watch(selectedWorkspaceClientProvider)),
);

final Override counterBookPortFromApp = counterBookPortProvider.overrideWith(
  (ref) => SupabaseCounterBook(ref.watch(selectedWorkspaceClientProvider)),
);

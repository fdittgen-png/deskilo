// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — the owners of the sheets in core/navigation/feature_sheets.dart,
// composed here where every feature is visible: money, profile and the
// workspace's messenger open them without importing the calendar, money
// or members feature.
import 'package:flutter/widgets.dart' show BuildContext, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref, WidgetRef;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/ids/request_id.dart';
import '../core/navigation/feature_sheets.dart'
    show FeatureSheet, clientRecordsOfferedProvider, clientRecordsOpenerProvider, featureSheetsProvider,
        memberProfileOpenerProvider, settingEditOpenerProvider, whatsappNumberOpenerProvider;
import '../core/navigation/needed_function.dart' show neededFunctionsProvider;
import '../core/navigation/note_money_records.dart';
import '../core/parties/number_forms_provider.dart';
import '../core/state/keeps_shown_people.dart';
import '../core/state/settled_value.dart';
import '../core/time/business_calendar.dart';
import '../features/calendar/presentation/widgets/access_sheet.dart';
import '../features/events/providers/event_providers.dart';
import '../features/events/providers/member_left_seam.dart';
import '../features/mcp/presentation/national_channels_sheet.dart';
import '../features/members/data/supabase_client_record_repository.dart';
import '../features/members/domain/client_record_repository.dart';
import '../features/members/presentation/member_profile_link.dart';
import '../features/members/presentation/widgets/client_records_tab.dart';
import '../features/members/providers/client_record_providers.dart';
import '../features/money/domain/line_unit.dart';
import '../features/money/domain/line_variant.dart';
import '../features/money/domain/order_project_choice.dart';
import '../features/money/domain/supplier_item_terms.dart';
import '../features/money/presentation/expense_category_names.dart';
import '../features/money/presentation/goods_back_seam.dart';
import '../features/money/presentation/invoicing/credit_goods_places_seam.dart';
import '../features/money/presentation/invoicing/credit_notes_off_seam.dart';
import '../features/money/presentation/note_money_records_of_money.dart';
import '../features/money/presentation/purchase_order_stock_seam.dart';
import '../features/money/presentation/screens/tax_reference_screen.dart';
import '../features/money/presentation/widgets/invoice_template_sheet.dart';
import '../features/money/presentation/widgets/membership_pause_notice.dart';
import '../features/money/presentation/widgets/money_settings_rows.dart';
import '../features/money/providers/agreed_articles_provider.dart' show agreedArticleSaverProvider;
import '../features/money/providers/billing_customer_names.dart';
import '../features/money/providers/book_profile_providers.dart' show holdRetentionPoliciesProvider;
import '../features/money/providers/class_times_follow_provider.dart';
import '../features/money/providers/customer_order_providers.dart'
    show orderProjectChoicesProvider, orderProjectsReadAgainProvider, orderServerSchemaProvider;
import '../features/money/providers/expense_category_providers.dart';
import '../features/money/providers/goods_form_provider.dart';
import '../features/money/providers/item_rates_provider.dart';
import '../features/money/providers/item_variants_provider.dart';
import '../features/money/providers/lease_site_names_provider.dart';
import '../features/money/providers/pickable_units_provider.dart';
import '../features/money/providers/purchase_draft_maker_provider.dart';
import '../features/money/providers/purchase_order_providers.dart' show purchaseUnitStepProvider;
import '../features/money/providers/service_sale_unit_provider.dart';
import '../features/money/providers/standalone_invoice_providers.dart' show invoiceServiceCatalogueProvider;
import '../features/money/providers/supplier_item_terms_provider.dart';
import '../features/money/providers/till_item_providers.dart';
import '../features/plan/providers/floor_plan_providers.dart' show levelsProvider;
import '../features/profile/presentation/widgets/whatsapp_dialog.dart';
import '../features/profile/providers/profile_providers.dart' show retentionPoliciesProvider;
import '../features/projects/providers/project_providers.dart' show projectListProvider;
import '../features/reservations/presentation/widgets/free_bookings_button.dart';
import '../features/stock/application/save_agreed_article.dart';
import '../features/stock/domain/group_unit_defaults.dart';
import '../features/stock/domain/stock_config.dart' show ItemUnitsChange, OwnUnit, StockItemConfig, StockUnitDraft, UnitChange, stockAddressJoint;
import '../features/stock/domain/unit_conversions.dart';
import '../features/stock/domain/workspace_units.dart';
import '../features/stock/presentation/credit_goods_places_impl.dart';
import '../features/stock/presentation/delivery_scan_field.dart' show deliveryCodesFromStock, deliveryScannerFromStock;
import '../features/stock/presentation/document_code_scanner.dart' show documentCodesFromStock;
import '../features/stock/presentation/goods_back_seam_impl.dart';
import '../features/stock/presentation/purchase_order_stock_seam_impl.dart';
import '../features/stock/presentation/stock_event_names.dart';
import '../features/stock/presentation/stock_item_form_open.dart' show StockItemForms;
import '../features/stock/presentation/unit_labels_sheet.dart' show unitLabelsFromStock;
import '../features/stock/providers/stock_providers.dart';
import '../features/stock/providers/workspace_units_providers.dart' as stock_units;
import '../features/workspace/domain/setting_place.dart';
import '../features/workspace/domain/site.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/installation_features_sheet.dart';
import '../features/workspace/presentation/widgets/setting_edit_sheet.dart';
import '../features/workspace/presentation/widgets/switched_off_notice.dart';
import '../features/workspace/providers/allocation_categories_provider.dart';
import '../features/workspace/providers/business_kind_providers.dart' show placesInUseProvider;
import '../features/workspace/providers/setting_places_provider.dart';
import '../features/workspace/providers/setting_services_provider.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_schema_providers.dart';
import 'billing_place_tariffs.dart';
import 'calendar/class_times_follow_sheet.dart';
import 'credit_note_switch_on.dart';
import 'device_erasure_wiring.dart';
import 'goods_leave_from.dart';
import 'guest_pass_places.dart';
import 'item_customer_codes.dart';
import 'join_plan.dart';
import 'lease_places_wiring.dart';
import 'left_business_wiring.dart';
import 'member_time_deciders.dart';
import 'membership_pause_notice.dart';
import 'needed_functions.dart';
import 'place_page/place_uses_wiring.dart';
import 'project_places/project_places_wiring.dart';
import 'received_invoices_wiring.dart';
import 'setup_time_page.dart';
import 'shell/start_page_menu.dart';
import 'stock_expiry_print.dart';
import 'stock_purchase_drafts.dart';
import 'stock_service_creator.dart';
import 'stored_plan_picture_wiring.dart';
import 'till_items_wiring.dart';

/// Puts the openers in a scope's overrides (main.dart, the demonstration,
/// the widget tests' standard scope).
final List<Override> featureSheetsFromApp = [
  startPageMenuFromApp,
  goodsLeaveFromApp,
  goodsPlaceReadingApp,
  memberTimeDecidersFromApp,
  projectPlacesFromApp,
  deviceErasureFromApp,
  leftBusinessFromApp,
  goodsInStockApp,
  itemCustomerCodesFromApp,
  documentCodesFromStock,
  deliveryScannerFromStock,
  deliveryCodesFromStock,
  unitLabelsFromStock,
  storedPlanPictureFromApp,
  receivedInvoicesFromApp, // the originals of the received invoices, for the export of a business
  featureSheetsProvider.overrideWithValue({
    FeatureSheet.dataAccess: showAccessSheet,
    FeatureSheet.taxReferenceEditor: (context, ref) =>
        showTaxReferenceScreen(context, canEdit: true),
    FeatureSheet.installationFeatures: (context, ref) => showInstallationFeaturesSheet(context),
    FeatureSheet.nationalChannels: (context, ref) => showNationalChannelsSheet(context),
    // #4766 -- money's settings sheets, opened from the workspace's settings (the workspace never imports money).
    FeatureSheet.invoiceTemplate: showInvoiceTemplateSheet,
    FeatureSheet.reminderRules: MoneySettingsRows.openReminderRules,
    FeatureSheet.billingRules: MoneySettingsRows.openBillingRules,
    FeatureSheet.mailSender: _openMailSender,
  }),
  memberProfileOpenerProvider.overrideWithValue(openMemberProfile),
  // the field a conversation needs filled before it goes on in WhatsApp (directory never imports the profile's pages).
  whatsappNumberOpenerProvider.overrideWithValue(WhatsappDialog.ask),
  // the one setting a page of another feature needs changed (money never imports the workspace's settings for it).
  settingEditOpenerProvider.overrideWithValue(SettingEditSheet.openKey),
  // #4182 -- a customer's client records, from the billing customer's record (money never imports members).
  clientRecordsOpenerProvider.overrideWithValue(
    (context, ref, {required workspaceId, required memberId}) => showClientRecordsSheet(context,
        workspaceId: workspaceId, memberId: memberId, rights: clientRecordRightsOf(ref, memberId)),
  ),
  clientRecordsOfferedProvider.overrideWith((ref) => clientRecordsShown(
    featureOn: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.clientRecords),
    held: ref.watch(myPermissionsProvider),
  )),
  // the names a client of the list of reads is shown by: those of every other page (the workspace's, handed to the members' pages here).
  clientRecordNamesProvider.overrideWith(
    (ref) => ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
  ),
  // #4795 -- the business's calendar for any feature, from its captured context (they never import the workspace).
  businessCalendarProvider.overrideWith((ref) => ref.watch(readyWorkspaceContextProvider)?.calendar),
  // #4766 -- the invoices and payments a message references, from money (the workspace never imports it).
  noteMoneyRecordsProvider.overrideWithValue(const MoneyNoteRecords()),
  // #4619 — the business's floors, read from the plan for the kind sheet (the workspace never imports it).
  placesInUseProvider.overrideWith((ref) async => (await ref.watch(levelsProvider.future)).length),
  // Where the setup guide leads to record the first time, read from the projects (the workspace never imports them).
  setupTimePageFromProjects,
  // #4171 — what the stock adds to the order pane (money never imports it).
  purchaseOrderStockSeamProvider.overrideWithValue(const StockPurchaseOrderSeam()),
  goodsBackFromStock,
  // A button whose work needs a second function says which one while it is off (money and the studio never import the switch).
  neededFunctionsProvider.overrideWithValue(const SwitchedFunctions()),
  // Credit notes met while they are off are switched on from the invoice.
  creditNotesSwitchOnProvider.overrideWithValue(switchCreditNotesOn),
  // The places credited goods can be put at (money never imports the stock).
  creditGoodsPlacesProvider.overrideWithValue(const StockCreditGoodsPlaces()),
  // #4916 — the places' own prices /billing lists, read from the plan (money never imports it).
  billingPlaceTariffsFromPlan,
  // #4964 — a bill's quantity read in its order line's unit by the business's general conversions (one step).
  purchaseUnitStepProvider.overrideWith((ref, workspaceId) async {
    final general = await ref.watch(stock_units.unitConversionListProvider(workspaceId).future);
    return (String from, String to) => unitFactor(from: from, to: to, general: general);
  }),
  // #4350 — a new item is made as a service, by the money feature's command (the stock never imports it).
  stockServiceCreatorProvider.overrideWith(MoneyStockServiceCreator.new),
  // #4431 — the expiry report is printed by the report engine (the stock never imports it).
  stockExpiryPrinterProvider.overrideWithValue(const MoneyStockExpiryPrinter()),
  // #4534 — the retention policies a new hold may name: the business's active records (money never imports the profile feature).
  holdRetentionPoliciesProvider.overrideWith((ref, workspaceId) async => [
    for (final p in await ref.watch(retentionPoliciesProvider(workspaceId).future))
      if (!p.retired) (id: p.id, name: p.name),
  ]),
  // #4551 — the categories a cost allocation rule picks from: the business's expense categories, by the text a purchase filed
  // under each holds (the workspace feature never imports money).
  allocationCategoriesProvider.overrideWith((ref, workspaceId) async => [
    for (final c in await ref.watch(expenseCategoriesProvider(workspaceId).future))
      AllocationCategory(filed: c.filedText, active: !c.retired, name: (l10n) => expenseCategoryName(l10n, c)),
  ]),
  // #4471 — the units a form picks from: the business's own, or the six of before (money never imports the stock).
  pickableUnitsProvider.overrideWith((ref, workspaceId) {
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.unitsOfMeasure);
    final all = ref.watch(stock_units.workspaceUnitListProvider(workspaceId)).value ?? builtInUnits;
    return [
      for (final u in pickableUnits(all, unitsOn: on)) LineUnit(code: u.code, label: u.label, unEceCode: u.unEceCode),
    ];
  }),
  // #4479 — an order line of a stocked item is in a unit that converts to its inventory unit (money never imports the stock).
  itemOrderUnitsProvider.overrideWith((ref, key) async {
    // everything is watched before the first await: a line reads this once with nobody listening, so the provider may be
    // disposed while the stock answers, and a watch after that throws. A read not awaited in the end fails unheard.
    final commands = ref.watch(stockConfigCommandsProvider);
    final unitsRead = ref.watch(stock_units.workspaceUnitListProvider(key.workspaceId).future)..ignore();
    final generalRead = ref.watch(stock_units.unitConversionListProvider(key.workspaceId).future)..ignore();
    final groupRead = _groupUnits(ref, key.workspaceId, key.itemId)..ignore();
    final config = await commands.item(key.workspaceId, key.itemId);
    if (config == null || !config.stockable) return null;
    final units = await unitsRead;
    final general = await generalRead;
    // #4479 -- the units its group sells and buys it in count as the item's, as they do on the server (`unit_factor`, 0992)
    final group = await groupRead;
    final codes = convertibleUnitCodes(inventoryUnit: config.inventoryUnit, itemUnits: group.unitsWith([...config.units, ...config.ownUnitDrafts]), units: units, general: general);
    final offered = [
      for (final u in units)
        if (codes.contains(u.code)) LineUnit(code: u.code, label: u.label, unEceCode: u.unEceCode),
    ];
    final supplied = key.supplierId == null
        ? null
        : (await commands.mappings(key.workspaceId))
              .where((m) => m.active && m.supplierId == key.supplierId && m.itemId == key.itemId && (m.purchaseUnit ?? '').isNotEmpty)
              .map((m) => m.purchaseUnit!)
              .firstOrNull;
    final own = group.purchaseStart(config.ownPurchase);
    final start = [supplied, own, config.inventoryUnit].firstWhere((c) => c != null && codes.contains(c), orElse: () => null);
    final sold = group.saleStart(config.ownSale);
    final sale = [sold, config.inventoryUnit].firstWhere((c) => c != null && codes.contains(c), orElse: () => null);
    return ItemOrderUnits(units: offered, defaultUnit: start, saleUnit: sale, inventoryUnit: config.inventoryUnit, packageUnits: [for (final u in config.units) u.unit]);
  }),
  // #4546 — the unit a service is sold in is its own value, kept by the stock's units command (money never imports the stock).
  serviceSaleUnitProvider.overrideWith((ref, key) async => (await ref.watch(stockConfigCommandsProvider).item(key.workspaceId, key.serviceId))?.ownSale?.unit ?? ''),
  // a service whose stock is kept is changed in the stock's form for goods (money never imports the stock)
  goodsFormOpenerProvider.overrideWith(
    (ref) => !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)
        ? null
        : (context, page, {required workspaceId, required serviceId, required onServiceSettings}) => StockItemForms.openItem(
            context,
            page,
            workspaceId: workspaceId,
            itemId: serviceId,
            onServiceSettings: onServiceSettings,
          ),
  ),
  // the planned times a changed class leaves alone are said in the planner's sheet (money never imports the sessions)
  classTimesFollowProvider.overrideWith(
    (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions) ? offerTimesLeftAlone : null,
  ),
  // a new item from an order to a supplier is made in the same form; the server asks for both rights
  newGoodsFormProvider.overrideWith((ref) {
    final held = ref.watch(myPermissionsProvider);
    return ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement) &&
            held.contains(WorkspacePermission.manageStock) &&
            held.contains(WorkspacePermission.manageServices)
        ? (context, page, {required workspaceId}) => StockItemForms.openNew(context, page, workspaceId)
        : null;
  }),
  // what is on sale at the till is chosen in the stock's list (money never imports the stock)
  tillItemChooserProvider.overrideWith(tillItemChooserFromStock),
  serviceSaleUnitSaverProvider.overrideWith(
    (ref) => ({required workspaceId, required serviceId, required unit}) async {
      final commands = ref.read(stockConfigCommandsProvider);
      final config = await commands.item(workspaceId, serviceId);
      if (config == null) return;
      await commands.saveItemUnits(
        workspaceId,
        itemId: serviceId,
        expectedRevision: config.revision,
        requestId: newRequestId(),
        change: ItemUnitsChange(sale: UnitChange.to(unit.isEmpty ? null : OwnUnit(unit: unit))),
      );
    },
  ),
  // #4544 — the active variants of a stocked item, for the goods line that sells it (money never imports the stock).
  itemVariantsProvider.overrideWith((ref, key) async => [
    for (final v in await ref.watch(stockConfigCommandsProvider).variants(key.workspaceId, key.itemId))
      if (v.active && v.id != null) LineVariant(id: v.id!, label: v.label, priceCents: v.priceCents),
  ]),
  // #4516 — a unit the item cannot convert to yet is made one of its authored conversions, on the line (money never imports the stock).
  itemConversionSaverProvider.overrideWith((ref) {
    // only for whoever may edit the stock of an item: without the right the line has no way to add one
    if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock)) return null;
    return ({required workspaceId, required itemId, required unit, required factorNum, required factorDen}) async {
      final commands = ref.read(stockConfigCommandsProvider);
      final config = await commands.item(workspaceId, itemId);
      if (config == null || !config.stockable || config.units.any((u) => u.unit == unit)) return false;
      await commands.saveItem(
        workspaceId,
        StockItemConfig(
          itemId: config.itemId,
          revision: config.revision,
          stockable: config.stockable,
          purchasable: config.purchasable,
          sellable: config.sellable,
          inventoryUnit: config.inventoryUnit,
          tracking: config.tracking,
          shelfLifeDays: config.shelfLifeDays,
          units: [...config.units, StockUnitDraft(unit: unit, factorNum: factorNum, factorDen: factorDen)],
          codes: config.codes,
        ),
        newRequestId(),
      );
      return true;
    };
  }),
  // The projects a project order may name: the project list's (money never imports the projects).
  orderProjectChoicesProvider.overrideWith((ref, workspaceId) async {
    // a failure is handed on at once: the book's own next tries would hold its future back
    final read = ref.watch(projectListProvider(workspaceId));
    if (read.error case final error?) Error.throwWithStackTrace(error, read.stackTrace ?? StackTrace.empty);
    final book = await ref.watch(projectListProvider(workspaceId).future);
    return [
      for (final p in book.projects)
        OrderProjectChoice(
          id: p.id,
          title: p.title,
          customerId: p.customer,
          starts: p.starts,
          ends: p.ends,
          closed: p.closed,
        ),
    ];
  }),
  orderServerSchemaProvider.overrideWith((ref) => ref.watch(currentWorkspaceSchemaProvider)),
  orderProjectsReadAgainProvider.overrideWith((ref) => (workspaceId) => ref.invalidate(projectListProvider(workspaceId))),
  // #4479 — the VAT rates an item is under, its own or its group's (money never imports the stock).
  itemRatesInForceProvider.overrideWith((ref, workspaceId) async {
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockItemGroups)) return const {};
    return ref.watch(itemGroupsProvider).ratesInForce(workspaceId);
  }),
  // #4521 — what a supplier's article says for a purchase, read through the stock's one reader (money never imports the stock).
  supplierItemTermsProvider.overrideWith((ref, key) async {
    final found = await ref.watch(supplierTermsReaderProvider).termsFor(key.workspaceId, supplierId: key.supplierId, itemId: key.itemId);
    if (found == null) return null;
    final t = found.terms;
    return SupplierItemTerms(
      articleRef: found.articleRef,
      purchaseUnit: found.purchaseUnit,
      description: t.description,
      netPriceCents: t.netPriceCents,
      priceCurrency: t.priceCurrency,
      minOrderQuantity: t.minOrderQuantity,
      orderMultiple: t.orderMultiple,
      leadDays: t.leadDays,
    );
  }),
  // The purchase draft an order's page makes: for whoever may buy, where every function the server's command asks for is on.
  purchaseDraftMakerProvider.overrideWith((ref) {
    if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases)) return null;
    final on = ref.watch(enabledFeaturesSyncProvider);
    const needed = {WorkspaceFeature.stockManagement, WorkspaceFeature.stockReorder, WorkspaceFeature.purchaseOrders};
    return on.containsAll(needed) ? StockPurchaseDrafts(ref) : null;
  }),
  // A price agreed on an order is written to the supplier's article, by who may change the stock (money never imports it).
  agreedArticleSaverProvider.overrideWith((ref) {
    if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock)) return null;
    return (workspaceId, article, requestId) => saveAgreedArticle(ref.read(stockConfigCommandsProvider), workspaceId, article, requestId);
  }),
  // #4495 — the places a setting may name, each with its full path as site › place (the workspace feature never imports the stock).
  settingPlacesProvider.overrideWith((ref, workspaceId) async {
    final places = await ref.watch(stockConfigCommandsProvider).places(workspaceId);
    return [
      for (final p in places)
        if (p.active && p.isAddressable) SettingPlace(id: p.id, code: p.code, path: p.addressPath.split(stockAddressJoint).join(' › ')),
    ];
  }),
  // the services a setting may name (the workspace feature never imports the money feature)
  settingServicesProvider.overrideWith((ref, workspaceId) async => [
    for (final s in await ref.watch(invoiceServiceCatalogueProvider).services(workspaceId)) (id: s.id, name: s.name),
  ]),
  // the places a guest pass cannot have (the money feature reads no bookings)
  guestPassTakenSeatsFromApp,
  // what a lease and a place say of each other
  ...leasePlacesFromApp,
  ...placeUsesFromApp,
  functionOffNoticeFromWorkspace,
  // #4498 — the names of the sites, for a lease form (the money feature reads no more of the workspace than it has to).
  leaseSiteNamesProvider.overrideWith((ref) => {for (final s in ref.watch(sitesProvider).value ?? const <Site>[]) s.id: s.name}), // empty-ok: no sites read yet means no names to show
  // #4294 — the names the low-stock notice of the inbox reads (events never import the stock).
  eventNameSourcesProvider.overrideWithValue(const [stockEventNames]),
  // the plan under a request to join (events never import the money)
  joinPlanProvider.overrideWith(joinPlanOf),
  // the pause in the member's own finances (the money reads no more of the workspace than it has to)
  membershipPauseNoticeProvider.overrideWithValue((memberId) => MembershipPauseNotice(memberId: memberId)),
  // the line that a member left frees their coming bookings (events never import the reservations)
  memberLeftActionProvider.overrideWithValue((id, name) => FreeBookingsButton(memberId: id, name: name)),
  // whoever is billed has a name wherever members are named (the workspace never imports money).
  memberNameSourcesProvider.overrideWithValue(const [billingCustomerNames]),
  // a VAT number typed in a form is held against the forms of the countries this business knows
  numberFormsProvider.overrideWith((ref) => ref.watch(readyWorkspaceContextProvider)?.taxReference.set),
];

/// #4479 -- the units an item reads of its group, for a line that starts in one: none while the groups feature is off.
Future<GroupUnitDefaults> _groupUnits(Ref ref, String workspaceId, String itemId) async {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockItemGroups)) return GroupUnitDefaults.none;
  return GroupUnitDefaults.of(await ref.watch(itemGroupsProvider).effective(workspaceId, itemId));
}

/// #3673 -- the open business's e-mail sender; nothing while no business is open.
Future<void> _openMailSender(BuildContext context, WidgetRef ref) async {
  final workspaceId = ref.read(currentWorkspaceProvider).value?.id;
  if (workspaceId != null) await MoneySettingsRows.openMailSender(context, ref, workspaceId);
}

/// #4182 -- what the person may do on [memberId]'s client records, from their rights here.
ClientRecordRights clientRecordRightsOf(WidgetRef ref, String memberId) {
  final held = ref.read(myPermissionsProvider);
  return ClientRecordRights(
    canWrite: held.contains(WorkspacePermission.writeClientRecords),
    canRecordConsent: held.contains(WorkspacePermission.recordClientConsent),
    isCustomer: ref.read(myMemberProvider).value?.id == memberId,
    seesRecords: clientRecordsReadable(held),
    canAudit: held.contains(WorkspacePermission.auditClientRecords),
    canExport: held.contains(WorkspacePermission.administerClientRecords),
  );
}

/// Those of the rights [held] in the business that open something of the client records to read, in the records' words.
Set<ClientRecordRight> clientRecordRightsHeld(Set<WorkspacePermission> held) => {
  if (held.contains(WorkspacePermission.readClientRecords)) ClientRecordRight.read,
  if (held.contains(WorkspacePermission.administerClientRecords)) ClientRecordRight.administer,
  if (held.contains(WorkspacePermission.recordClientConsent)) ClientRecordRight.recordConsent,
  if (held.contains(WorkspacePermission.auditClientRecords)) ClientRecordRight.audit,
};

/// #4182 -- the live client records, on the selected business's client (main.dart).
final Override clientRecordsFromApp = clientRecordRepositoryProvider.overrideWith(
  (ref) => SupabaseClientRecordRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// Taking goods of a delivery back, done by the stock; named, so that a test of the money alone can put its own in its place.
@visibleForTesting
final goodsBackFromStock = goodsBackSeamProvider.overrideWithValue(const StockGoodsBackSeam());

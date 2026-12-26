// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4485 — the kinds of master data a business keeps, as one registry: every
// list a picker reads or the business configures has a card on the Master
// data page (/settings/master-data), and its editor is reached from there
// (docs/AGENT_RULES.md "Master data lives on the Master data page"). A kind
// names the existing screen that edits it and the features that screen's
// route asks; the permission is the one the route table asks
// (route_access.dart), so a card is shown exactly to whom its screen opens.
import 'package:flutter/material.dart';

import '../../core/help/help_anchors.dart';
import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../l10n/app_localizations.dart';
import '../route_access.dart';
import '../space_rental/rate_card_access.dart';

/// The groups of the page, in the order it shows them.
enum MasterDataGroup {
  measures,
  catalogue,
  placesAndStock,
  partners,
  organisation;

  /// The group's title.
  String title(AppLocalizations l10n) => switch (this) {
    measures => l10n.masterDataGroupMeasures,
    catalogue => l10n.masterDataGroupCatalogue,
    placesAndStock => l10n.masterDataGroupPlaces,
    partners => l10n.masterDataGroupPartners,
    organisation => l10n.organisationTitle,
  };

  /// The guide section the group's help symbol opens.
  String get anchor => switch (this) {
    measures => HelpAnchor.masterDataMeasures,
    catalogue => HelpAnchor.masterDataCatalogue,
    placesAndStock => HelpAnchor.masterDataPlaces,
    partners => HelpAnchor.masterDataPartners,
    organisation => HelpAnchor.masterDataOrganisation,
  };
}

/// One kind of master data: its group, the screen that edits it and the
/// features that screen's route asks. In the order the page shows them.
enum MasterDataKind {
  // #4485 — the units are always reachable: the pickers read them whether
  // or not the units feature is on (it governs the advanced uses only).
  units(MasterDataGroup.measures, Routes.settingsUnits, Icons.straighten, []),
  vatRates(MasterDataGroup.measures, Routes.vat, Icons.percent_outlined, [
    WorkspaceFeature.vatManagement,
  ]),
  items(MasterDataGroup.catalogue, Routes.stockItems, Icons.category_outlined, [
    WorkspaceFeature.stockManagement,
  ]),
  itemGroups(
    MasterDataGroup.catalogue,
    Routes.stockGroups,
    Icons.folder_copy_outlined,
    [WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups],
  ),
  services(
    MasterDataGroup.catalogue,
    Routes.services,
    Icons.room_service_outlined,
    [WorkspaceFeature.services],
  ),
  // #3633 -- the passes and memberships that pay for the sessions
  sessionProducts(
    MasterDataGroup.catalogue,
    Routes.sessionProducts,
    Icons.confirmation_number_outlined,
    [WorkspaceFeature.sessionPasses],
  ),
  // #4653 -- what the business sells on its pricing page: day packages, carnets and the fee bands of its tariff
  dayPackages(MasterDataGroup.catalogue, Routes.billing, Icons.inventory_2_outlined, [WorkspaceFeature.moneyTab]),
  carnets(
    MasterDataGroup.catalogue,
    Routes.billing,
    Icons.confirmation_number_outlined,
    [WorkspaceFeature.moneyTab, WorkspaceFeature.placeBooking, WorkspaceFeature.carnets],
  ),
  feeBands(MasterDataGroup.catalogue, Routes.billing, Icons.stacked_bar_chart_outlined, [WorkspaceFeature.moneyTab]),
  // #4718 -- every membership, pass and single use the business sells, on one page
  useCatalogue(MasterDataGroup.catalogue, Routes.useCatalogue, Icons.style_outlined, [WorkspaceFeature.useCatalogue]),
  // the freight, packing and handling a quote or an order can carry
  deliveryCharges(
    MasterDataGroup.catalogue,
    Routes.moneyChargeCodes,
    Icons.local_shipping_outlined,
    [WorkspaceFeature.salesOrders, WorkspaceFeature.deliveryCharges],
  ),
  places(
    MasterDataGroup.placesAndStock,
    Routes.stockPlaces,
    Icons.place_outlined,
    [WorkspaceFeature.stockManagement],
  ),
  // the till drawer adds and edits the tills and opens each till's layout
  tills(
    MasterDataGroup.placesAndStock,
    Routes.tillDrawer,
    Icons.point_of_sale_outlined,
    [WorkspaceFeature.counterTillSessions],
  ),
  // #4514 — the reasons of cash in and out and of a count's difference
  cashReasons(
    MasterDataGroup.placesAndStock,
    Routes.tillCashReasons,
    Icons.label_outline,
    [WorkspaceFeature.counterTillSessions, WorkspaceFeature.counterCashReasons],
  ),
  // #4530 — the categories the till groups its keys under
  tillCategories(
    MasterDataGroup.placesAndStock,
    Routes.tillCategories,
    Icons.category_outlined,
    [WorkspaceFeature.counterTillSessions, WorkspaceFeature.tillCategories],
  ),
  // #4466 — the till boards: one connected by its QR code or its typed code
  devices(
    MasterDataGroup.placesAndStock,
    Routes.settingsDevices,
    Icons.developer_board_outlined,
    [WorkspaceFeature.counterEmbeddedTerminal],
  ),
  // #3630 -- the rooms sessions are given in
  sessionRooms(
    MasterDataGroup.placesAndStock,
    Routes.sessionRooms,
    Icons.meeting_room_outlined,
    [WorkspaceFeature.sessions],
  ),
  // #4690 -- what renting out each office or level costs
  spaceRentalFees(
    MasterDataGroup.placesAndStock,
    Routes.spaceRental,
    Icons.key_outlined,
    placeRentalFeatures,
  ),
  suppliers(
    MasterDataGroup.partners,
    Routes.moneySuppliers,
    Icons.storefront_outlined,
    [],
    anyOf: supplierFeatures,
  ),
  supplierContactRoles(
    MasterDataGroup.partners,
    Routes.moneySupplierContactRoles,
    Icons.badge_outlined,
    [WorkspaceFeature.supplyExpenses, WorkspaceFeature.supplierContacts],
  ),
  customers(
    MasterDataGroup.partners,
    Routes.moneyCustomers,
    Icons.people_outline,
    [WorkspaceFeature.billingCustomers],
  ),
  customerGroups(
    MasterDataGroup.partners,
    Routes.moneyCustomerGroups,
    Icons.groups_outlined,
    [WorkspaceFeature.billingCustomers],
  ),
  expenseCategories(
    MasterDataGroup.organisation,
    Routes.moneyExpenseCategories,
    Icons.sell_outlined,
    [WorkspaceFeature.expenseCategories],
  ),
  serviceCategories(
    MasterDataGroup.organisation,
    Routes.moneyServiceCategories,
    Icons.category_outlined,
    [WorkspaceFeature.serviceCategories],
  ),
  accountingExportProfiles(
    MasterDataGroup.organisation,
    Routes.moneyAccountingExportProfiles,
    Icons.rule_folder_outlined,
    [WorkspaceFeature.accountingExportProfiles],
  ),
  retentionPolicies(
    MasterDataGroup.organisation,
    Routes.settingsRetentionPolicies,
    Icons.history_toggle_off_outlined,
    [WorkspaceFeature.privacyRecords],
  ),
  dataStores(
    MasterDataGroup.organisation,
    Routes.settingsDataStores,
    Icons.storage_outlined,
    [WorkspaceFeature.privacyRecords],
  ),
  vatFilingProfiles(
    MasterDataGroup.organisation,
    Routes.moneyVatFilingProfiles,
    Icons.assignment_ind_outlined,
    [WorkspaceFeature.vatFilingProfiles],
  ),
  paymentTermProfiles(
    MasterDataGroup.organisation,
    Routes.moneyPaymentTermProfiles,
    Icons.event_available_outlined,
    [WorkspaceFeature.paymentTermProfiles],
  ),
  // #4996 -- how each journal numbers its documents
  numberSequences(
    MasterDataGroup.organisation,
    Routes.settingsNumberSequences,
    Icons.format_list_numbered,
    [WorkspaceFeature.numberSequences],
  ),
  bankAccounts(
    MasterDataGroup.organisation,
    Routes.moneyBankAccounts,
    Icons.account_balance_outlined,
    [WorkspaceFeature.bankImport],
  ),
  // #4645 -- the accounts each site books to, and which account each entry books to
  chartOfAccounts(
    MasterDataGroup.organisation,
    Routes.bookChart,
    Icons.account_tree_outlined,
    [WorkspaceFeature.moneyTab, WorkspaceFeature.accountingBook],
  ),
  // #3630 -- who gives the sessions
  sessionPractitioners(
    MasterDataGroup.organisation,
    Routes.sessionPractitioners,
    Icons.badge_outlined,
    [WorkspaceFeature.sessions],
  ),
  // #3631 -- the weekly classes and the sessions they make
  sessionTimetable(
    MasterDataGroup.organisation,
    Routes.sessionTimetable,
    Icons.calendar_view_week_outlined,
    [WorkspaceFeature.sessions],
  ),
  sites(
    MasterDataGroup.organisation,
    Routes.settingsSites,
    Icons.business_outlined,
    [WorkspaceFeature.multiSite],
  );

  const MasterDataKind(this.group, this.route, this.icon, this.features, {this.anyOf = const []});

  final MasterDataGroup group;

  /// The existing screen that edits this kind.
  final String route;
  final IconData icon;

  /// Every feature the route's guard asks.
  final List<WorkspaceFeature> features;

  /// The functions that share the screen: one of them is enough. Empty where [features] says it all.
  final List<WorkspaceFeature> anyOf;

  /// The kind's name, as its screen is titled.
  String title(AppLocalizations l10n) => switch (this) {
    units => l10n.featureUnitsOfMeasureTitle,
    vatRates => l10n.vatRatesTile,
    items => l10n.stockItemsTitle,
    itemGroups => l10n.itemGroupsTitle,
    services => l10n.servicesTitle,
    places => l10n.stockPlacesTitle,
    tills => l10n.masterDataTills,
    cashReasons => l10n.cashReasonsTitle,
    tillCategories => l10n.tillCategoriesTitle,
    devices => l10n.devicePairingTitle,
    suppliers => l10n.bookRoleSuppliers,
    supplierContactRoles => l10n.supplierContactRolesTitle,
    customers => l10n.billingCustomersTitle,
    customerGroups => l10n.customerGroupsTitle,
    deliveryCharges => l10n.documentChargesTitle,
    bankAccounts => l10n.bankAccountsTitle,
    chartOfAccounts => l10n.bookChartPageTitle,
    spaceRentalFees => l10n.spaceRentalFeesTitle,
    expenseCategories => l10n.expenseCategoriesTitle,
    paymentTermProfiles => l10n.paymentTermProfilesTitle,
    numberSequences => l10n.numberSequencesTitle,
    serviceCategories => l10n.serviceCategoriesTitle,
    accountingExportProfiles => l10n.accountingExportProfilesTitle,
    retentionPolicies => l10n.retentionPoliciesTitle,
    dataStores => l10n.dataStoresTitle,
    vatFilingProfiles => l10n.featureVatFilingProfilesTitle,
    sessionRooms => l10n.sessionRoomsTitle,
    sessionPractitioners => l10n.sessionPractitionersTitle,
    sessionTimetable => l10n.sessionTimetableTitle,
    sessionProducts => l10n.sessionProductsTitle,
    dayPackages => l10n.billingPackages,
    carnets => l10n.carnetsTitle,
    feeBands => l10n.billingFeeBands,
    useCatalogue => l10n.useCatalogueTitle,
    sites => l10n.featureMultiSite,
  };

  /// One line of what the kind is.
  String description(AppLocalizations l10n) => switch (this) {
    units => l10n.measureUnitsSubtitle,
    vatRates => l10n.masterDataVatDesc,
    items => l10n.masterDataItemsDesc,
    itemGroups => l10n.masterDataItemGroupsDesc,
    services => l10n.masterDataServicesDesc,
    places => l10n.masterDataPlacesDesc,
    tills => l10n.masterDataTillsDesc,
    cashReasons => l10n.cashReasonsSubtitle,
    tillCategories => l10n.tillCategoriesSubtitle,
    devices => l10n.devicePairingSubtitle,
    suppliers => l10n.masterDataSuppliersDesc,
    supplierContactRoles => l10n.masterDataSupplierContactRolesDesc,
    customers => l10n.masterDataCustomersDesc,
    customerGroups => l10n.customerGroupsSubtitle,
    deliveryCharges => l10n.chargeCodesSubtitle,
    bankAccounts => l10n.bankAccountsSubtitle,
    chartOfAccounts => l10n.masterDataBookChartDesc,
    spaceRentalFees => l10n.masterDataSpaceRentalDesc,
    expenseCategories => l10n.masterDataExpenseCategoriesDesc,
    paymentTermProfiles => l10n.masterDataPaymentTermProfilesDesc,
    numberSequences => l10n.masterDataNumberSequencesDesc,
    serviceCategories => l10n.masterDataServiceCategoriesDesc,
    accountingExportProfiles => l10n.masterDataAccountingExportProfilesDesc,
    retentionPolicies => l10n.masterDataRetentionPoliciesDesc,
    dataStores => l10n.masterDataDataStoresDesc,
    vatFilingProfiles => l10n.vatFilingProfilesSubtitle,
    sessionRooms => l10n.masterDataSessionRoomsDesc,
    sessionPractitioners => l10n.masterDataSessionPractitionersDesc,
    sessionTimetable => l10n.masterDataSessionTimetableDesc,
    sessionProducts => l10n.masterDataSessionProductsDesc,
    dayPackages => l10n.masterDataDayPackagesDesc,
    carnets => l10n.masterDataCarnetsDesc,
    feeBands => l10n.masterDataFeeBandsDesc,
    useCatalogue => l10n.useCatalogueSubtitle,
    sites => l10n.masterDataSitesDesc,
  };

  /// The everyday words that lead to the kind beside its name, separated by commas; empty for a kind found by its name
  /// alone.
  String searchWords(AppLocalizations l10n) => switch (this) {
    deliveryCharges => l10n.searchWordsFunctionDeliveryCharges,
    items => l10n.searchWordsPageItems,
    _ => '',
  };

  /// Whether this kind's screen opens for someone holding [held] where
  /// [featureOn] answers the business's features: what its route asks. The page of the rental prices also opens to whoever
  /// keeps the lease or the rented floors; they set no price, so its card is for those who do.
  bool opensFor(
    bool Function(WorkspaceFeature) featureOn,
    Set<WorkspacePermission> held,
  ) => this == spaceRentalFees
      ? seesRentedOut(featureOn, held)
      : features.every(featureOn) && (anyOf.isEmpty || anyOf.any(featureOn)) && mayOpen(route, held);
}

/// The kinds whose screens open for this person in this business, in order.
List<MasterDataKind> masterDataKindsFor(
  bool Function(WorkspaceFeature) featureOn,
  Set<WorkspacePermission> held,
) => [
  for (final k in MasterDataKind.values)
    if (k.opensFor(featureOn, held)) k,
];

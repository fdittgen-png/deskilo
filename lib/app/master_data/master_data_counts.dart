// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4485 — how many records a kind of master data holds: the length of the
// list its own screen reads, through that screen's own provider, so the card
// and the screen never disagree and a read is shared, not repeated. A read
// that fails stays a failure (the card shows it), never a count of zero.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

import '../../core/devices/connected_boards_provider.dart';
import '../../features/money/providers/accounting_export_profile_providers.dart';
import '../../features/money/providers/bank_statement_providers.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/book_profile_providers.dart' show bookAccountsProvider;
import '../../features/money/providers/charge_code_providers.dart' show chargeCodesProvider;
import '../../features/money/providers/credit_providers.dart' show creditProductsProvider;
import '../../features/money/providers/customer_group_providers.dart' show customerGroupsProvider;
import '../../features/money/providers/expense_category_providers.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/money/providers/payment_term_profile_providers.dart';
import '../../features/money/providers/service_catalogue_providers.dart';
import '../../features/money/providers/service_category_providers.dart';
import '../../features/money/providers/space_rental_providers.dart' show spaceRentalLinesProvider;
import '../../features/money/providers/supplier_providers.dart';
import '../../features/money/providers/till_drawer_providers.dart';
import '../../features/money/providers/use_catalogue_providers.dart' show useCatalogueProvider;
import '../../features/money/providers/vat_filing_profile_providers.dart';
import '../../features/profile/providers/profile_providers.dart' show privacyDataStoresProvider, retentionPoliciesProvider;
import '../../features/sessions/providers/session_product_providers.dart' show sessionProductsProvider;
import '../../features/sessions/providers/session_providers.dart' show sessionPractitionersProvider, sessionRoomsProvider, sessionTimetableProvider;
import '../../features/stock/providers/stock_providers.dart';
import '../../features/stock/providers/workspace_units_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'master_data_kinds.dart';

/// The read whose length is the count of [kind] in [workspaceId].
ProviderBase<AsyncValue<List<Object?>>> masterDataSource(
  MasterDataKind kind,
  String workspaceId,
) => switch (kind) {
  MasterDataKind.units => workspaceUnitListProvider(workspaceId),
  MasterDataKind.vatRates => vatRatesInForceProvider, // #4658 a rate switched off is not counted
  MasterDataKind.items => stockItemsProvider(workspaceId),
  MasterDataKind.itemGroups => itemGroupListProvider(workspaceId),
  MasterDataKind.services => serviceCatalogueProvider, // #4547 the services, not the products
  MasterDataKind.places => stockPlaceConfigsProvider(workspaceId),
  MasterDataKind.tills => tillDrawerProvider(workspaceId),
  MasterDataKind.cashReasons => cashReasonsProvider(workspaceId),
  MasterDataKind.tillCategories => tillCategoriesProvider(workspaceId),
  MasterDataKind.devices => connectedTillBoardsProvider(workspaceId),
  MasterDataKind.suppliers => suppliersProvider(workspaceId),
  MasterDataKind.supplierContactRoles => supplierContactRolesProvider(workspaceId),
  MasterDataKind.customers => billingCustomersProvider(workspaceId),
  MasterDataKind.customerGroups => customerGroupsProvider(workspaceId),
  MasterDataKind.deliveryCharges => chargeCodesProvider(workspaceId),
  MasterDataKind.bankAccounts => bankAccountsProvider(workspaceId),
  MasterDataKind.chartOfAccounts => bookAccountsProvider, // #4645 every site's accounts
  MasterDataKind.spaceRentalFees => spaceRentalLinesProvider(workspaceId), // #4690, #4720 the rate-card lines
  MasterDataKind.expenseCategories => expenseCategoriesProvider(workspaceId),
  MasterDataKind.paymentTermProfiles => paymentTermProfilesProvider(workspaceId),
  MasterDataKind.numberSequences => numberSequencesProvider, // #4996 one series per journal
  MasterDataKind.serviceCategories => serviceCategoriesProvider(workspaceId),
  MasterDataKind.accountingExportProfiles => accountingExportProfilesProvider(workspaceId),
  MasterDataKind.retentionPolicies => retentionPoliciesProvider(workspaceId),
  MasterDataKind.dataStores => privacyDataStoresProvider(workspaceId),
  MasterDataKind.vatFilingProfiles => vatFilingProfilesProvider(workspaceId),
  MasterDataKind.sessionRooms => sessionRoomsProvider(workspaceId),
  MasterDataKind.sessionPractitioners => sessionPractitionersProvider(workspaceId),
  MasterDataKind.sessionTimetable => sessionTimetableProvider(workspaceId),
  MasterDataKind.sessionProducts => sessionProductsProvider(workspaceId),
  MasterDataKind.dayPackages => allPackagesProvider, // #4653
  MasterDataKind.carnets => creditProductsProvider,
  MasterDataKind.feeBands => feeBandsProvider,
  MasterDataKind.useCatalogue => useCatalogueProvider(workspaceId), // #4718
  MasterDataKind.sites => sitesProvider,
};

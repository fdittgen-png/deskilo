// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the purchases process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../setup_process.dart';
import '../workspace_feature.dart';

/// The purchases levels, lowest first. They stand on the money page and the services, which come with `statements`:
/// what a business buys does not depend on the invoices it issues.
const List<SetupLevel> purchasesLevels = [
  SetupLevel('none', features: {}),
  SetupLevel(
    'expenses',
    needs: {SetupProcess.money: 'statements'},
    features: {
      WorkspaceFeature.supplyExpenses,
      WorkspaceFeature.scheduledExpenses,
      WorkspaceFeature.supplierContacts,
      WorkspaceFeature.expenseCategories,
    },
  ),
  SetupLevel(
    'full',
    needs: {SetupProcess.money: 'statements'},
    features: {
      WorkspaceFeature.purchases,
      WorkspaceFeature.purchaseAnalytics,
      WorkspaceFeature.foreignCurrencyPurchases,
      WorkspaceFeature.purchaseOrders,
      // #4442
      WorkspaceFeature.unitsOfMeasure,
    },
  ),
];

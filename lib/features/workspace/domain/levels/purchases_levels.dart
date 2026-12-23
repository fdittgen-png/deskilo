// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the purchases process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../setup_process.dart';
import '../workspace_feature.dart';

/// The purchases levels, lowest first.
const List<SetupLevel> purchasesLevels = [
  SetupLevel('none', features: {}),
  SetupLevel(
    'expenses',
    needs: {SetupProcess.money: 'invoices'},
    features: {
      WorkspaceFeature.supplyExpenses,
      WorkspaceFeature.expenseRepartition,
      WorkspaceFeature.expenseRepartitionWizard,
      WorkspaceFeature.scheduledExpenses,
      WorkspaceFeature.supplierContacts,
      WorkspaceFeature.expenseCategories,
    },
  ),
  SetupLevel(
    'full',
    needs: {SetupProcess.money: 'invoices'},
    features: {
      WorkspaceFeature.purchases,
      WorkspaceFeature.premisesLease,
      WorkspaceFeature.assetRegister,
      WorkspaceFeature.purchaseAnalytics,
      WorkspaceFeature.foreignCurrencyPurchases,
      WorkspaceFeature.purchaseOrders,
      // what a freelance teacher earns is owed as one bill a month
      WorkspaceFeature.sessionFreelanceFees,
      // #4184
      WorkspaceFeature.counterReceipts,
      // #4367
      WorkspaceFeature.counterTillSessions,
      // #4373
      WorkspaceFeature.counterOfflineCash,
      // #4442
      WorkspaceFeature.unitsOfMeasure,
      WorkspaceFeature.counterTillLayout,
      WorkspaceFeature.counterReceiptPrinter,
      WorkspaceFeature.counterEmbeddedTerminal,
      WorkspaceFeature.counterCashReasons,
      WorkspaceFeature.counterStockOnKeys,
      WorkspaceFeature.tillCategories,
      WorkspaceFeature.counterTagSales,
      WorkspaceFeature.counterTseDe,
      WorkspaceFeature
          .counterIscaFr, // #4448, #4368, #4466, #4514, #4520, #4530, #4369
    },
  ),
];

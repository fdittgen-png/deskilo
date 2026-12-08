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
      // #3824 — the goods ledger: what is bought and kept on a shelf; #4561 its goods leave on deliveries.
      WorkspaceFeature.stockManagement, WorkspaceFeature.goodsDelivery,
      // #4169 — lots and expiry on those goods.
      WorkspaceFeature.stockLots,
      // #4171 — a delivery put away into stock.
      WorkspaceFeature.stockReceiving,
      // #4170 — goods taken out for use or as a loss.
      WorkspaceFeature.stockTakeOut,
      // #4294 — reorder points, low-stock alerts and the replenishment list.
      WorkspaceFeature.stockReorder,
      // #4172 — bounded returns and corrections of stock movements.
      WorkspaceFeature.stockReturns,
      // #4172 — counts of stock, approved before they move it.
      WorkspaceFeature.stockCounts,
      // #4295 — scheduled cycle counts; #4537 — a count's coded reasons.
      WorkspaceFeature.stockCycleCounts, WorkspaceFeature.stockCountReasons,
      // #4361 item groups; #4523 shelf labels and price tags.
      WorkspaceFeature.stockItemGroups, WorkspaceFeature.stockLabels,
      // #4362 — RFID tags.
      WorkspaceFeature.stockTags,
      // #4359 — scanning.
      WorkspaceFeature.stockScanning,
      // #4184
      WorkspaceFeature.counterReceipts,
      // #4367
      WorkspaceFeature.counterTillSessions,
      // #4364
      WorkspaceFeature.stockTagReads,
      // #4431
      WorkspaceFeature.stockExpiryReport,
      // #4435
      WorkspaceFeature.stockHandlingUnits,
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

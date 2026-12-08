// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the tax process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../setup_process.dart';
import '../workspace_feature.dart';

/// The tax levels, lowest first.
const List<SetupLevel> taxLevels = [
  SetupLevel('none', features: {}),
  SetupLevel(
    'vat',
    needs: {SetupProcess.money: 'invoices'},
    features: {
      WorkspaceFeature.vatManagement,
      WorkspaceFeature.vatRateHistory,
      WorkspaceFeature.vatGroups,
      WorkspaceFeature.vatCounterparty,
      WorkspaceFeature.supplyClassification,
      WorkspaceFeature.vatDeclarations,
      WorkspaceFeature.vatFilingProfiles, // #4533
      WorkspaceFeature.inputVat,
      WorkspaceFeature.viesVerification,
      WorkspaceFeature.recapitulativeStatement,
      WorkspaceFeature.salesTax,
      WorkspaceFeature.vatReport,
    },
  ),
  SetupLevel(
    'books',
    needs: {SetupProcess.money: 'invoices'},
    features: {
      WorkspaceFeature.accountingBook,
      WorkspaceFeature.accountingPeriods,
      WorkspaceFeature.accountingConnectors,
      WorkspaceFeature.accountingExportProfiles, // #4532
      WorkspaceFeature.bankImport,
      WorkspaceFeature.einvoiceCustomerDelivery,
      WorkspaceFeature.mtdSubmission,
    },
  ),
];

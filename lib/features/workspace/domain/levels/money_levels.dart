// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the money process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../workspace_feature.dart';

/// The money levels, lowest first.
const List<SetupLevel> moneyLevels = [
  SetupLevel('none', features: {}),
  // Essentiel (ADR 0047): what members owe, without invoices or VAT.
  SetupLevel(
    'statements',
    features: {
      WorkspaceFeature.moneyTab,
      WorkspaceFeature.dataAccessLog,
      WorkspaceFeature.financeFaces,
      WorkspaceFeature.memberReports,
      WorkspaceFeature.services,
      WorkspaceFeature.serviceCategories,
      WorkspaceFeature.promotions, // #4529, #4681
      WorkspaceFeature.accessorySupplements,
      WorkspaceFeature.priceNegotiations,
    },
  ),
  SetupLevel(
    'invoices',
    features: {
      WorkspaceFeature.invoicing,
      WorkspaceFeature.workspaceStatus,
      // #3673 — invoices by e-mail, with the same sender.
      WorkspaceFeature.invoiceEmail,
      WorkspaceFeature.adminInvoicing,
      // #4165 — a customer invoice without a member-month.
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.invoiceCreditNotes, // #4558
      WorkspaceFeature.invoiceSettlement,
      WorkspaceFeature.invoiceJourney,
      WorkspaceFeature.invoicingWizard,
      WorkspaceFeature.numberSequences,
      WorkspaceFeature.paymentTermProfiles,
      WorkspaceFeature.invoicePdfTemplate,
      WorkspaceFeature.invoiceAddressWindow,
      // #4164 — the people and businesses invoiced without an account.
      WorkspaceFeature.billingCustomers,
      WorkspaceFeature.businessesOnOtherServers,
    },
  ),
];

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
      // #3308 — selling passes at the desk needs the invoices it issues.
      WorkspaceFeature.invoicing,
      WorkspaceFeature.workspaceStatus,
      WorkspaceFeature.usageReport,
      // #3673 — invoices by e-mail, with the same sender.
      WorkspaceFeature.invoiceEmail,
      WorkspaceFeature
          .useCatalogue, // #4718 the passes and memberships on one page
      WorkspaceFeature.adminInvoicing,
      WorkspaceFeature.subscriptionInvoices,
      WorkspaceFeature.usageInvoices,
      // #4165 — a customer invoice without a member-month.
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.invoiceCreditNotes, // #4558
      WorkspaceFeature.usageRecords,
      WorkspaceFeature.invoiceSettlement,
      WorkspaceFeature.invoiceJourney,
      WorkspaceFeature.invoicingWizard,
      WorkspaceFeature.settlementFold,
      WorkspaceFeature.numberSequences,
      WorkspaceFeature.memberPaymentTerms, WorkspaceFeature.paymentTermProfiles,
      WorkspaceFeature.invoicePdfTemplate,
      WorkspaceFeature.invoiceAddressWindow,
      // #4164 — the people and businesses invoiced without an account.
      WorkspaceFeature.billingCustomers,
      // #4166, #4623 — the offers made to them before an invoice, and what they then order.
      WorkspaceFeature.customerQuotes, WorkspaceFeature.salesOrders,
      // an order may name a customer met once, who stays out of the customer list
      WorkspaceFeature.oneTimeCustomers,
      // #4178 — and the engagement a service becomes once it is ordered.
      WorkspaceFeature.serviceFulfilment,
      WorkspaceFeature.sessions,
      WorkspaceFeature.sessionPasses, // #3630, #3633 the sessions a studio gives its services as
      WorkspaceFeature.sessionNotices, // #3639 and what a person who booked is told
      WorkspaceFeature.sessionAppointments, // #3637 and the appointments booked in a practitioner's free time
      WorkspaceFeature.sessionRequests, // and the classes one joins on request
      WorkspaceFeature.sessionRoomReservations, // and the rooms its practitioners reserve
      WorkspaceFeature.sessionRoomHire, // and pay for, when it is for their own work
      WorkspaceFeature.projectSchedule,
    },
  ),
];

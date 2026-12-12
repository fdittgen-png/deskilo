// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../l10n/app_localizations.dart';
import 'demo_link.dart';
import 'demo_persona.dart';
import 'demo_space_ids.dart';

/// Start in the normal operational screen, with the permissions of the
/// person doing the work. Opening a case never approves or posts anything.
typedef DemoRecovery = ({String task, String context, DemoLink link});

List<DemoRecovery> demoRecoveryCases(AppLocalizations l) {
  DemoRecovery task(String title, String detail, String route, {
    String space = demoFirstSpaceId,
    DemoPersona asPerson = DemoPersona.owner,
  }) => (
    task: title,
    context: detail,
    link: DemoLink(persona: asPerson, workspaceId: space, to: route),
  );

  return [
    task(l.invoiceRemindAction, 'Bruno Kessler · ${l.invoiceStatusPartiallyPaid} · ${l.invoiceBalance}', '/invoices'),
    task(l.purchaseOrderReceive, 'Coffee beans · ${l.purchaseOrderStatePartlyReceived} · ${l.purchaseOrderReceiveRejectionReason}',
        '/money/purchase-orders'),
    task(l.quotesTitle, 'Hanna Weiss · ${l.quoteStatusDeclined}', '/money/quotes'),
    task(l.ordersTitle, 'Atelier Lumi · ${l.orderStatusCancelled}', '/money/orders'),
    task(l.spaceRentalRentOut, '${l.spaceRentalWholeSite} · ${l.leaseTitle}', '/money/space-rental'),
    task(l.eventTypePaymentAttemptUnreadable, 'Bruno Kessler · Mollie', '/events'),
    task(l.bankStatementsTitle, l.counterSaleReconcile, '/money/accounting'),
    task(l.setupStepTitleApprovals, 'OT-APPROVAL · ${l.eventReject}', '/money/purchases/approvals'),
    task(l.eventTypeStockCountOverdue, l.permModuleStock, '/stock/cycle-counts'),
    task(l.stockReorderLowTitle, l.permModuleStock, '/stock/reorder'),
    task(l.counterSaleReturn, l.counterSaleRefund, '/till/receipts'),
    task(l.tillTitle, l.tillCashReasonCountDifference, '/till/drawer'),
    task(l.sessionRosterTitle, 'Hugo Lambert · ${l.sessionRosterStateNoShow}', '/sessions/roster'),
    task(l.sessionBookingTitle, 'Pilates · ${l.sessionBookingWaitingUnnumbered} · ${l.sessionBookingCancel}',
        '/sessions/book', asPerson: DemoPersona.member),
    task(l.demoExampleStudio, l.sessionPlannerCancelled, '/sessions/timetable', space: demoStudioSpaceId),
    task(l.demoExamplePracticeWho, l.invoicePageMoreReminders, '/invoices', space: demoPracticeSpaceId),
    task(l.demoExampleConsultancyWho, l.quoteStatusAccepted, '/money/quotes',
        space: demoFreelancerSpaceId, asPerson: DemoPersona.member),
    task(l.demoExampleShopWho, l.stockExpiryScopeBoth, '/stock/expiry',
        space: demoShopSpaceId, asPerson: DemoPersona.member),
  ];
}

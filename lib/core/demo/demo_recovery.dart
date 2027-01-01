// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../l10n/app_localizations.dart';
import '../navigation/routes.dart';
import 'demo_fixture.dart';
import 'demo_link.dart';
import 'demo_persona.dart';
import 'demo_space_ids.dart';
import 'demo_spaces.dart';
import 'seed/demo_class_bookings.dart' show demoTodayPlaces;
import 'seed/demo_customer_quote_seed.dart';
import 'seed/demo_two_records_seed.dart';

/// Who did not come to a class of today.
const _whoMissed = 'Hugo Lambert';

/// Record IDs are session-local. Resolve them after the workspace opens,
/// keeping arbitrary document paths out of the public URL allowlist.
enum DemoRecord { instalment, receipt, dispatch, supplierBill, uncertainInvoice, twoRecords, missedClass }

class RecoveryLink extends DemoLink {
  const RecoveryLink({required super.persona, required super.workspaceId, required super.to, this.record});

  final DemoRecord? record;

  /// Puts into [fixture], before the visitor sees it, what only this example has.
  void arrange(DemoFixture fixture) {
    if (record != DemoRecord.twoRecords) return;
    fixture.stores.home.billingCustomers.seed(demoFirstSpaceId, demoDelormeAgain);
  }

  String destination(DemoFixture fixture) {
    final base = to!;
    if (workspaceId != demoFirstSpaceId) return base;
    switch (record) {
      case DemoRecord.instalment:
        final match = fixture.money.invoiceMatchesStore.values
            .where((m) => m.invoiceId.startsWith('demo-h-inv-member-2-') && m.resolution == 'under_accepted')
            .firstOrNull;
        return match == null ? base : '$base/${match.invoiceId}';
      case DemoRecord.receipt:
        final order = fixture.stores
            .at(DemoSpaceKey.home)
            .orders
            .orders
            .where((o) => o.lines.any((l) => l.serviceId == 'demo-item-beans'))
            .firstOrNull;
        return order == null ? base : '$base/order/${order.id}';
      case DemoRecord.dispatch:
        final id = demoDeliveredInvoiceId(fixture.money, demoFirstSpaceId);
        return id == null ? base : '$base/$id';
      case DemoRecord.supplierBill:
        return '$base/doc/demo-bill-beans';
      case DemoRecord.uncertainInvoice:
        return '$base/demo-invoice-chiara';
      case DemoRecord.twoRecords:
        return Routes.moneyCustomer(demoTwiceAtDeskId);
      case DemoRecord.missedClass:
        final missed = demoTodayPlaces(fixture.seededAt).entries
            .where((c) => c.value.any((p) => p.person == _whoMissed))
            .firstOrNull;
        return missed == null ? base : Routes.sessionRosterOf(missed.key);
      case null:
        return base;
    }
  }
}

/// Start in the normal operational screen, with the permissions of the
/// person doing the work. Opening a case never approves or posts anything.
typedef DemoRecovery = ({String task, String context, RecoveryLink link});

List<DemoRecovery> demoRecoveryCases(AppLocalizations l) {
  DemoRecovery task(
    String title,
    String detail,
    String route, {
    DemoRecord? record,
    String space = demoFirstSpaceId,
    DemoPersona asPerson = DemoPersona.owner,
  }) => (
    task: title,
    context: detail,
    link: RecoveryLink(record: record, persona: asPerson, workspaceId: space, to: route),
  );

  return [
    task(
      l.invoiceRemindAction,
      'Bruno Kessler · ${l.invoiceStatusPartiallyPaid} · ${l.invoiceBalance}',
      '/invoices',
      record: DemoRecord.instalment,
    ),
    task(
      l.purchaseOrderReceive,
      '${l.demoNameCoffeeBeans} · ${l.purchaseOrderStatePartlyReceived} · ${l.purchaseOrderReceiveRejectionReason}',
      '/money/purchase-orders',
      record: DemoRecord.receipt,
    ),
    task(
      l.goodsDeliverSheetTitle,
      "Chiara Rossi · ${l.demoNameMugs} · ${l.goodsLineLeft('8', '20')}",
      '/invoices',
      record: DemoRecord.dispatch,
    ),
    task(
      l.bookRoleSuppliers,
      '${l.demoNameCoffeeBeans} · ${l.invoiceStatusPartiallyPaid}',
      '/money/purchases',
      record: DemoRecord.supplierBill,
    ),
    task(
      l.customerPageInvoices,
      'Chiara Rossi · Peppol · ${l.overviewNeedsAttention}',
      '/invoices',
      record: DemoRecord.uncertainInvoice,
    ),
    task(
      l.recordJoinTitle,
      'Margaux Delorme · ${l.alreadyHereProbably}',
      '/money/customers',
      record: DemoRecord.twoRecords,
    ),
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
    task(
      l.sessionRosterTitle,
      '$_whoMissed · ${l.sessionRosterStateNoShow}',
      Routes.sessionRoster,
      record: DemoRecord.missedClass,
    ),
    task(
      l.sessionBookingTitle,
      'Pilates · ${l.sessionBookingWaitingUnnumbered} · ${l.sessionBookingCancel}',
      '/sessions/book',
      asPerson: DemoPersona.member,
    ),
    task(l.demoExampleStudio, 'Yoga Flow · Studio A', '/sessions/timetable', space: demoStudioSpaceId),
    task(l.demoExamplePracticeWho, l.invoicePageMoreReminders, '/invoices', space: demoPracticeSpaceId),
    task(
      l.demoExampleConsultancyWho,
      l.quoteStatusAccepted,
      '/money/quotes',
      space: demoFreelancerSpaceId,
      asPerson: DemoPersona.member,
    ),
    task(
      l.demoExampleShopWho,
      l.stockExpiryScopeBoth,
      '/stock/expiry',
      space: demoShopSpaceId,
      asPerson: DemoPersona.member,
    ),
  ];
}

// SPDX-License-Identifier: AGPL-3.0-or-later




import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../events/domain/workspace_event.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/domain/overage_policy.dart';
import '../../../workspace/domain/payment_instructions.dart';
import '../../../workspace/providers/workspace_schema_providers.dart';
import '../../domain/business_link.dart' show NewLinkedRecordKind;
import '../../domain/linked_write_refusal.dart';
import '../../domain/member_account.dart';
import '../../domain/money_tool_rights.dart';
import '../../domain/payment_intent.dart';
import '../../domain/purchase.dart' show purchaseManagePermission;
import '../../domain/sales_policy.dart' show SalesPolicy;
import '../../domain/seller_address.dart' show StoredSeller, storedSellerOf;
import '../../domain/statement.dart';
import '../../domain/supplier_party_link.dart' show billingCustomersManagePermission;
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../invoice_status.dart';
import '../widgets/online_payment_status_card.dart';

/// Everything the Money tab READS, watched once per build (#2494): the
/// space, the member, the browsed month's statement, the ledger and the
/// derived values the layouts share. Each `ref.watch` is the one the screen
/// made before it was split — the scope of a rebuild is unchanged.
class MoneyViewData {
  MoneyViewData._({
    this.reads = const ReadsAnswer.answered(),
    required this.workspace,
    required this.member,
    required this.statementAsync,
    required this.settlement,
    required this.ledger,
    required this.pendingEvents,
    required this.onlineAttempts,
    required this.account,
    required this.features,
    required this.format,
    this.permissionNames = const {},
  });

  factory MoneyViewData.watch(WidgetRef ref, String period) {
    final member = ref.watch(myMemberProvider).value;
    final statementAsync = ref.watch(myStatementProvider(period));
    final invoices = ref.watch(shownInvoicesProvider);
    final matches = ref.watch(invoiceMatchesProvider);
    // The member's month is asked for once they are known; the page waits for them anyway.
    final settlement = member == null ? null : ref.watch(monthSettlementProvider(member.id, period));
    final ledger = ref.watch(myLedgerProvider);
    final events = ref.watch(eventsProvider);
    final intents = ref.watch(myPaymentIntentsProvider);
    return MoneyViewData._(
      // #3680 — the bill is shown only when every read it is built from
      // answered; the empty fallbacks below are never on screen otherwise.
      reads: ReadsAnswer.of([invoices, matches, ?settlement, ledger, events, intents]),
      workspace: ref.watch(currentWorkspaceProvider).value,
    format: ref.watch(appFormatProvider),
      member: member,
      statementAsync: statementAsync,
      // #510 — once an invoice covers the browsed month, the DOCUMENT
      // decides settled/outstanding (its payment usually lands in a later
      // month). RLS scopes both providers to the member's own rows.
      // The value of the read before stays while the same month is read again: without it a paid month would show the
      // ledger's balance for a moment.
      settlement: settlement?.value,
      ledger: ledger.value ?? const <LedgerEntry>[], // empty-ok: shown only when `reads` answered
      pendingEvents: events.value ?? const [], // empty-ok: shown only when `reads` answered
      // #1637 — the month's online attempts the provider has not confirmed.
      onlineAttempts: OnlinePaymentStatusCard.shown(
        intents.value ?? const [], // empty-ok: shown only when `reads` answered
        period,
      ),
      // #512 — the REAL cross-month position, above the per-month bill.
      account: ref.watch(myAccountProvider).value,
      features: ref.watch(enabledFeaturesSyncProvider),
      permissionNames: purchasePermissionNames(ref),
    );
  }

  /// #3680 — whether the reads the bill is built from answered.
  final ReadsAnswer reads;

  /// Repeats the reads the bill is built from.
  static void retry(WidgetRef ref) => ref
    ..invalidate(monthSettlementProvider)
    ..invalidate(invoicesProvider)
    ..invalidate(invoiceMatchesProvider)
    ..invalidate(myLedgerProvider)
    ..invalidate(eventsProvider)
    ..invalidate(myPaymentIntentsProvider);

  /// The month's balance as every page states it; null while there is no statement, or while the part that no invoice
  /// holds is not known.
  int? get monthBalance => switch (statement) { final s? => monthBalanceCents(s.balanceCents, settlement), null => null };

  /// #4628 — what a page shows while its business is not read: the progress, or the failure with Try again; never a
  /// blank page.
  static Widget workspaceStandIn(WidgetRef ref) => readsStandIn(ref, [currentWorkspaceProvider]) ?? const LoadingView();

  /// The number of the open business's server; null while it has not answered.
  static int? serverSchema(WidgetRef ref) => ref.watch(currentWorkspaceSchemaProvider);

  /// #2577 — only the gates, for a page that shows doors and no statement:
  /// nothing of the month is read.
  factory MoneyViewData.gates(WidgetRef ref) => MoneyViewData._(
    workspace: ref.watch(currentWorkspaceProvider).value,
    format: ref.watch(appFormatProvider),
    member: ref.watch(myMemberProvider).value,
    statementAsync: const AsyncValue.data(null),
    settlement: null,
    ledger: const [],
    pendingEvents: const [],
    onlineAttempts: const [],
    account: null,
    features: ref.watch(enabledFeaturesSyncProvider),
    permissionNames: purchasePermissionNames(ref),
  );

  /// The country a new customer or supplier starts in: the business's own, or '' while it is not read. For a button that
  /// opens the form; nothing is watched.
  static String homeCountry(WidgetRef ref) => ref.read(currentWorkspaceProvider).settled?.countryCode ?? '';

  final Workspace? workspace;
  final Member? member;
  final AsyncValue<Statement?> statementAsync;
  final PeriodSettlement? settlement;
  final List<LedgerEntry> ledger;
  final List<WorkspaceEvent> pendingEvents;
  final List<PaymentIntent> onlineAttempts;
  final MemberAccount? account;
  final Set<WorkspaceFeature> features;

  /// #3627 — the permissions I hold, by name: the money tools ask them as
  /// their routes do ([MoneyToolRights]).
  final Set<String> permissionNames;
  bool _holdsAny(Set<String> rights) => rights.any(permissionNames.contains);

  /// The permission names used by the purchase entry points.
  /// #4643 -- the rights a money page asks, by their enum behind one door.
  static bool mayIssueInvoices(WidgetRef ref) => ref.watch(mayIssueInvoicesProvider);

  /// Whether the person reads what customers owe and what they ordered: who issues invoices or reads the finances does.
  static bool mayReadCustomerMoney(WidgetRef ref) =>
      mayIssueInvoices(ref) || purchasePermissionNames(ref).contains('viewFinances');
  static bool mayManageBillingCustomers(WidgetRef ref) => ref.watch(mayManageBillingCustomersProvider);

  /// Whether the person may add a customer now: the right to, in a business that keeps customers.
  static bool mayAddBillingCustomer(WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers) &&
      mayManageBillingCustomers(ref);

  /// Whether the person may make a customer a member: the right to manage both, in a business that keeps members without
  /// an account.
  static bool mayMakeMembers(WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.managedProfiles) &&
      mayManageBillingCustomers(ref) &&
      mayManageMembers(ref);

  /// Whether the person keeps the members of the business, with the details of those who have no account.
  static bool mayManageMembers(WidgetRef ref) => purchasePermissionNames(ref).contains('manageMembers');

  /// Whether the person may open the page of a member: who reads the list of the members or manages them.
  static bool mayOpenMembers(WidgetRef ref) =>
      purchasePermissionNames(ref).any(const {'manageMembers', 'viewDirectory'}.contains);

  /// Has the members and their names read again, after a customer became one of them.
  static void refreshMembers(WidgetRef ref) {
    ref.invalidate(workspaceMembersProvider);
    memberNameReads.forEach(ref.invalidate);
  }

  /// Runs [open] once the list of the members is read, and holds the list until it is done: the page of a member opens
  /// only for somebody the list holds.
  static Future<void> withMembers(WidgetRef ref, Future<void> Function() open) async {
    final members = ref.listenManual(workspaceMembersProvider, (_, _) {});
    try {
      await ref.read(workspaceMembersProvider.future);
      await open();
    } finally {
      members.close();
    }
  }

  /// Whether the business reminds of what is not paid: only then may the rules of the reminders be changed.
  static bool remindersOn(WidgetRef ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.dunning);

  /// Whether the person may add to the business's own lists: a service category, for one.
  static bool mayChangeSettings(WidgetRef ref) => ref.watch(mayChangeSettingsProvider);

  /// Whether the person may add an item or a service to the catalogue.
  static bool mayManageServices(WidgetRef ref) => ref.watch(mayManageServicesProvider);

  /// Whether the business keeps goods in stock, whatever the person may do with them.
  static bool keepsStock(WidgetRef ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement);

  /// Whether the person finds the goods of the business under Stock: the feature is on, and they may see or change them.
  static bool maySeeItems(WidgetRef ref) => keepsStock(ref) && ref.watch(maySeeStockProvider);

  /// Whether the person may add a supplier.
  static bool mayManagePurchases(WidgetRef ref) => ref.watch(mayManagePurchasesProvider);

  /// Whether the person may write to a linked customer or supplier: messages are on, and the server lets them read the link.
  static bool mayWriteToLinked(WidgetRef ref, NewLinkedRecordKind kind) {
    final gates = MoneyViewData.gates(ref);
    return gates.features.contains(WorkspaceFeature.memberNotifications) &&
        gates._holdsAny(const {messagesPermission}) &&
        gates._holdsAny(switch (kind) {
          NewLinkedRecordKind.customer => customerLinkReaders,
          NewLinkedRecordKind.supplier => const {purchaseManagePermission},
        });
  }

  /// Whether the person may change the legal identity: the right its page asks at the door.
  static bool mayChangeLegalIdentity(WidgetRef ref) => ref.watch(mayChangeLegalIdentityProvider);

  /// The active business as a seller, read once where a form opens; null while no workspace is loaded.
  static StoredSeller? storedSeller(WidgetRef ref) {
    final workspace = ref.read(currentWorkspaceProvider).value;
    return workspace == null ? null : storedSellerOf(workspace);
  }

  /// Reads again what a saved legal identity changed: the business and its VAT rates.
  static void legalIdentitySaved(WidgetRef ref) => ref
    ..invalidate(myWorkspacesProvider)
    ..invalidate(vatRatesProvider);

  static Set<String> purchasePermissionNames(WidgetRef ref) => {
    for (final permission in ref.watch(myPermissionsProvider)) permission.wireName,
  };

  Statement? get statement => statementAsync.value;

  /// #4178 — service fulfilment is on: an accepted quote line may be followed.
  bool get serviceFulfilmentOn => features.contains(WorkspaceFeature.serviceFulfilment);

  /// #4623 SO2 — sales orders: an accepted quote becomes an order.
  bool get salesOrdersOn => features.contains(WorkspaceFeature.salesOrders);

  /// Quotes and orders go to linked businesses, and theirs come here.
  bool get linkedOrdersOn => features.contains(WorkspaceFeature.interWorkspaceOrders);

  /// The page of received e-invoices, the only place where an invoice of a supplier is refused; its route asks for the same two.
  bool get invoiceInboxOn => _on(WorkspaceFeature.invoicing) && _on(WorkspaceFeature.einvoiceCustomerDelivery);

  /// One-time customers: an order may be written for a customer met once, entered on the order itself.
  bool get oneTimeCustomersOn => features.contains(WorkspaceFeature.oneTimeCustomers);

  /// #4996 — customer quotes: their number series is listed beside the others.
  bool get customerQuotesOn => features.contains(WorkspaceFeature.customerQuotes);

  /// #4561 — goods leave on a delivery of their own: an invoice or a quote offers its goods to deliver.
  bool get goodsDeliveryOn => features.contains(WorkspaceFeature.goodsDelivery);

  /// Which policies an order, its customer and its customer's group can say something of: those whose function is on.
  Set<SalesPolicy> get salesPolicies => {
    if (salesOrdersOn && goodsDeliveryOn) SalesPolicy.partialDelivery,
    if (salesOrdersOn && features.contains(WorkspaceFeature.deliveryCharges)) SalesPolicy.deliveryCharges,
  };

  /// Whether the project book is available: its pages are shown, and an order may be a project order.
  bool get projectBookOn => features.contains(WorkspaceFeature.standaloneInvoicing);

  /// Whether the business writes invoices for goods or services.
  bool get itemisedInvoicesOn => features.contains(WorkspaceFeature.standaloneInvoicing);

  bool _on(WorkspaceFeature f) => features.contains(f);

  // The feature gates the Money tab reads; callers ask the question, not the
  // enum (#2494).
  bool get pdfExportOn => _on(WorkspaceFeature.pdfExport);
  bool get eventsTabOn => _on(WorkspaceFeature.eventsTab);
  bool get financeFacesOn => _on(WorkspaceFeature.financeFaces);
  bool get onlinePaymentsOn => _on(WorkspaceFeature.onlinePayments);
  bool get scheduledExpensesOn => _on(WorkspaceFeature.scheduledExpenses);
  bool get servicesOn => _on(WorkspaceFeature.services);
  bool get invoicingOn => _on(WorkspaceFeature.invoicing);
  bool get documentsOn => _on(WorkspaceFeature.documents);
  bool get usageRecordsOn => _on(WorkspaceFeature.usageRecords);
  bool get priceNegotiationsOn => _on(WorkspaceFeature.priceNegotiations);

  /// #494, #502 — the member's self-service letters.
  bool get memberReportsOn => _on(WorkspaceFeature.memberReports);

  /// #873 — the consumption report needs the records AND the letters.
  bool get usageReportOn =>
      memberReportsOn && _on(WorkspaceFeature.usageReport);

  /// #934 — the treasurer's view and the guided repartition are for those
  /// who manage the money.
  bool get statusToolOn =>
      _on(WorkspaceFeature.workspaceStatus) && _holdsAny(MoneyToolRights.status);
  /// #828, #3597 — the shared-expense distribution.
  bool get expenseRepartitionOn => _on(WorkspaceFeature.expenseRepartition);
  bool get repartitionWizardOn =>
      _on(WorkspaceFeature.expenseRepartitionWizard) &&
      _holdsAny(MoneyToolRights.repartitionWizard);

  /// #2567 — the suppliers are master data of the expense flows, for those
  /// who manage the money (the server decides who may write).
  bool get suppliersOn =>
      suppliersOpenWith(features) &&
      _holdsAny(MoneyToolRights.suppliers);

  /// Whether the person may open one supplier's page: a link to a supplier is drawn, and its links are read, only then.
  bool get supplierRecordOn =>
      suppliersOpenWith(features) &&
      _holdsAny(MoneyToolRights.supplierRecord);

  /// Whether the person may link a supplier to a member or a billing customer (both rights, as the server asks).
  bool get mayLinkSuppliers => permissionNames.containsAll(const [
    purchaseManagePermission,
    billingCustomersManagePermission,
  ]);

  /// #2863 — the supplier form may ask a company registry: the same
  /// verification VIES gives a member's VAT number.
  bool get supplierLookupOn => _on(WorkspaceFeature.viesVerification);

  /// Whether a customer's form may ask the same registry. The server answers for a business that has suppliers, to who
  /// holds `manageBilling`; managing the customers alone is not enough, so the form says no before the server does.
  bool get customerLookupOn =>
      supplierLookupOn && suppliersOpenWith(features) && permissionNames.contains('manageBilling');

  /// #4518 — the suppliers' contacts, their roles and the terms agreed with each supplier.
  bool get supplierContactsOn => _on(WorkspaceFeature.supplierContacts);

  /// #5282 — the business keeps its expense categories: a bill names one.
  bool get expenseCategoriesOn => _on(WorkspaceFeature.expenseCategories);

  /// #2573 — the purchase documents: a member's own receipts, and the
  /// supplier bills of those who manage them.
  bool get purchasesOn => _on(WorkspaceFeature.purchases);

  /// #5002 — purchase orders: their number series is listed beside the others.
  bool get purchaseOrdersOn => _on(WorkspaceFeature.purchaseOrders);
  bool get canRentOut => permissionNames.contains('manageBilling') && features.containsAll(const [
    WorkspaceFeature.placeBooking, WorkspaceFeature.spaceRental,
  ]);

  bool get premisesLeaseOn => _on(WorkspaceFeature.premisesLease);
  bool get assetRegisterOn => _on(WorkspaceFeature.assetRegister);
  bool get externalRoomsOn => _on(WorkspaceFeature.externalRooms);
  bool get accountingPeriodsOn => _on(WorkspaceFeature.accountingPeriods);
  bool get accountingConnectorsOn =>
      _on(WorkspaceFeature.accountingConnectors);
  bool get bankImportOn => _on(WorkspaceFeature.bankImport);
  bool get vatManagementOn => _on(WorkspaceFeature.vatManagement);
  bool get vatDeclarationsOn => _on(WorkspaceFeature.vatDeclarations);
  bool get numberSequencesOn => _on(WorkspaceFeature.numberSequences);
  bool get moneyTabOn => _on(WorkspaceFeature.moneyTab);

  /// 0042 — the owner put this member on the package plan.
  bool get onPackagePlan => member?.overagePolicy == OveragePolicy.package;

  /// #155 — how-to-pay card on an outstanding balance.
  PaymentInstructions get paymentInstructions =>
      PaymentInstructions.fromDb(workspace?.paymentInstructions ?? const {});

  String get currencyCode => workspace?.currencyCode ?? format.currencyCode;

  /// #3484 — the member's formats, for the amounts this view prints.
  final AppFormat format;

  MoneyFormat get currency => format.moneyIn(currencyCode);

  /// The online-payment card above the bill, when an attempt is pending.
  List<Widget> get attemptsCard => [
        if (onlineAttempts.isNotEmpty) ...[
          OnlinePaymentStatusCard(
            intents: onlineAttempts,
            currencyCode: currencyCode,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ];
}

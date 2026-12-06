// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/accounting_connection.dart'
    show accountingTransferReaders;
import '../../domain/bank/bank_records.dart'
    show bankMatchPermission, bankReconcilePermission, bankStatementReaders;
import '../../domain/premises_lease.dart' show leaseManagePermission;
import '../../domain/purchase.dart' show
        purchaseDecidePermission,
        purchaseManagePermission,
        purchaseOffsetPermission,
        purchasePayPermission;
import '../../domain/room_rental.dart' show roomRentalManagePermission;
import '../widgets/accounting_journals_sheet.dart';
import '../widgets/accounting_targets_sheet.dart';
import '../widgets/bank_statements_sheet.dart';
import '../widgets/book_periods_sheet.dart';
import '../widgets/consumption_sheet.dart';
import '../widgets/equipment_sheet.dart';
import '../widgets/expense_repartition_sheet.dart';
import '../widgets/expense_schedule_sheet.dart';
import '../widgets/expense_sheet.dart';
import '../widgets/expense_vat_fields.dart';
import '../widgets/management_tile.dart';
import '../widgets/money_faces_view.dart';
import '../widgets/premises_lease_sheet.dart';
import '../widgets/purchases_sheet.dart';
import '../widgets/rented_rooms_sheet.dart';
import 'accounting_status.dart';
import 'money_screen_ops.dart';
import 'money_view_data.dart';

/// The buttons of the Money tab, each built once and placed by whichever
/// layout is on (#720): classic column, landscape side panel or the faces.
/// Grouped by MEANING — what pays, what asks, what documents (#486 UX).
class MoneyActionSet {
  MoneyActionSet._({
    required this.recordPayment,
    required this.buyPackage,
    required this.requestButtons,
    required this.purchaseButtons,
    required this.invoices,
    required this.status,
    required this.wizard,
    required this.purchasesHub,
    required this.salesHub,
    required this.cashHub,
    required this.accountingHub,
  });

  /// Reads the member, the enabled features and the sheets' wiring of
  /// [context] once and builds every button.
  factory MoneyActionSet.build(
    BuildContext context,
    WidgetRef ref, {
    required MoneyScreenOps ops,
    required MoneyViewData data,
  }) {
    final l10n = context.l10n;
    final currency = data.currency;
    return MoneyActionSet._(
      recordPayment: FilledButton.icon(
        key: const ValueKey('money-record-payment'),
        onPressed: () => ops.sheets.recordPayment(currency),
        icon: const Icon(Icons.payments_outlined),
        label: Text(l10n.moneyRecordPayment),
      ),
      buyPackage: data.onPackagePlan ? _buyPackage(l10n, ops, currency) : null,
      requestButtons: _requestButtons(context, ref, l10n, ops, data),
      purchaseButtons: _purchaseButtons(context, ref, l10n, data),
      invoices: managementTile(
        on: data.invoicingOn,
        key: 'invoices-button',
        icon: Icons.receipt_long_outlined,
        title: l10n.featureInvoicing,
        subtitle: l10n.uxNavSales,
        onTap: () => context.push(Routes.invoices),
      ),
      status: managementTile(
        on: data.statusToolOn,
        key: 'workspace-status-button',
        icon: Icons.account_balance_outlined,
        title: l10n.statusTitle,
        subtitle: l10n.statusSubtitle,
        onTap: () => context.push(Routes.moneyStatus),
      ),
      // #2577 — the purchase and the sales side, each on its own page.
      purchasesHub: managementTile(
        on: data.purchasesOn && (data.member?.isAdmin ?? false),
        key: 'purchases-hub-button',
        icon: Icons.shopping_cart_outlined,
        title: l10n.hubPurchasesTitle,
        subtitle: l10n.hubPurchasesSubtitle,
        onTap: () => context.push(Routes.moneyPurchases),
      ),
      cashHub: managementTile(
        on: (data.statusToolOn || data.purchasesOn) &&
            (data.member?.isAdmin ?? false),
        key: 'cash-hub-button',
        icon: Icons.account_balance_wallet_outlined,
        title: l10n.hubCashTitle,
        subtitle: l10n.hubCashSubtitle,
        onTap: () => context.push(Routes.moneyCash),
      ),
      // The books, the tax and the identity: the page's own gate, so the
      // classic bar without a drawer reaches it too.
      accountingHub: managementTile(
        on: data.moneyTabOn &&
            ((data.member?.isOwner ?? false) ||
                ref.read(myPermissionsProvider).any(accountingPageRights.contains)),
        key: 'accounting-hub-button',
        icon: Icons.menu_book_outlined,
        title: l10n.hubAccountingTitle,
        subtitle: l10n.hubAccountingSubtitle,
        onTap: () => context.push(Routes.moneyAccounting),
      ),
      salesHub: managementTile(
        on: data.invoicingOn && (data.member?.isAdmin ?? false),
        key: 'sales-hub-button',
        icon: Icons.sell_outlined,
        title: l10n.bookReportJournalSales,
        subtitle: l10n.hubSalesSubtitle,
        onTap: () => context.push(Routes.invoices),
      ),
      wizard: managementTile(
        on: data.repartitionWizardOn,
        key: 'repartition-wizard-button',
        icon: Icons.pie_chart_outline,
        title: l10n.repartitionWizardTitle,
        subtitle: l10n.repartitionWizardSubtitle,
        onTap: () => context.push(Routes.moneyRepartitionWizard),
      ),
    );
  }

  final Widget recordPayment;

  /// Only for members the owner put on the package plan (0042) — it PAYS,
  /// so it lives with the payment.
  final Widget? buyPackage;

  /// What asks: expense, scheduled expenses, quota, consumption.
  final List<Widget> requestButtons;

  /// #2577 — what the space buys and owes, apart from what a member asks:
  /// suppliers, purchases, the lease, equipment, rented rooms and the
  /// periods of the books. Empty for whoever manages none of them.
  final List<Widget> purchaseButtons;

  /// #871 — the hand-off to invoice MANAGEMENT reads like every other
  /// management access in the app (the Settings tiles): a row with the
  /// management icon, a verb, and a chevron — never a button that repeats
  /// the name of the tab the person is already on.
  final Widget? invoices;

  /// #934 — the treasurer's view, for those who manage the money.
  final Widget? status;

  /// #934 — the guided repartition, for those who manage the money.
  final Widget? wizard;

  /// #2577 — the purchase and sales pages, for those who manage the money.
  final Widget? purchasesHub;
  final Widget? salesHub;
  final Widget? cashHub;
  final Widget? accountingHub;

  /// The workspace tools in their order.
  List<Widget> get workspaceTools =>
      [?invoices, ?status, ?wizard, ?salesHub, ?purchasesHub, ?cashHub, ?accountingHub];

  bool get hasWorkspaceTools => workspaceTools.isNotEmpty;

  /// #2577 — whether the person may capture supplier bills: purchases on
  /// and managePurchases.
  static bool canCaptureBills(WidgetRef ref, MoneyViewData data) =>
      data.purchasesOn &&
      ref
          .watch(myPermissionsProvider)
          .any((p) => p.wireName == purchaseManagePermission);

  /// #2577 — the cash side's doors: recorded money, never a bank balance.
  static List<Widget> cashDoors(
    BuildContext context,
    WidgetRef ref,
    MoneyViewData data,
  ) {
    final l10n = context.l10n;
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.wireName};
    final workspace = data.workspace;
    Widget door(String key, IconData icon, String title, VoidCallback onTap) =>
        ListTile(
          key: ValueKey(key),
          leading: Icon(icon),
          title: Text(title),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: onTap,
        );
    return [
      if (data.statusToolOn)
        door('cash-hub-in-out', Icons.account_balance_outlined,
            l10n.cashHubInOut, () => context.push(Routes.moneyStatus)),
      if (data.purchasesOn && workspace != null)
        door('cash-hub-to-pay', Icons.outbox_outlined, l10n.cashHubToPay,
            () => showPurchasesSheet(
                  context,
                  workspace.id,
                  canCapture: held.contains(purchaseManagePermission),
                  canPay: held.contains(purchasePayPermission),
                  canDecide: held.contains(purchaseDecidePermission),
                  canOffset: held.contains(purchaseOffsetPermission),
                  toPay: true,
                )),
      // #2380 — the statements, matching and reconciliation sit with the
      // cash, as well as with the books.
      ?_bankButton(ref, data),
    ];
  }

  /// #2577 — the purchase side's doors, for the purchases page.
  static List<Widget> purchaseDoors(
    BuildContext context,
    WidgetRef ref,
    MoneyViewData data,
  ) => _purchaseButtons(context, ref, context.l10n, data);

  static Widget _buyPackage(
    AppLocalizations l10n,
    MoneyScreenOps ops,
    MoneyFormat currency,
  ) =>
      FilledButton.tonalIcon(
        key: const ValueKey('buy-package-button'),
        onPressed: () => ops.sheets.buyPackage(currency),
        icon: const Icon(Icons.shopping_bag_outlined),
        label: Text(l10n.buyPackageButton),
      );

  static List<Widget> _requestButtons(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MoneyScreenOps ops,
    MoneyViewData data,
  ) {
    final currency = data.currency;
    Widget fitted(String text) => fittedLabel(text);
    return [
      OutlinedButton.icon(
        key: const ValueKey('money-submit-expense'),
        onPressed: () => whenExpenseVatRead(context, ref, unopened: null, () => showExpenseSheet(context, ref, currency)),
        icon: const Icon(Icons.receipt_long_outlined),
        label: fitted(l10n.moneySubmitExpense),
      ),
      // #767 — recurring expenses: the schedule list/create door, and the
      // occurrences presented for confirmation (cards below).
      if (data.scheduledExpensesOn)
        OutlinedButton.icon(
          key: const ValueKey('scheduled-expenses-button'),
          onPressed: () => showExpenseSchedulesSheet(context, ref, currency),
          icon: const Icon(Icons.event_repeat_outlined),
          label: fitted(l10n.scheduledExpensesTitle),
        ),
      OutlinedButton.icon(
        key: const ValueKey('quota-request-button'),
        onPressed: () => ops.sheets.requestQuota(ops.period),
        icon: const Icon(Icons.hourglass_top_outlined),
        label: fitted(l10n.quotaRequestButton),
      ),
      // Consumption follows the services feature (#146).
      if (data.servicesOn)
        OutlinedButton.icon(
          key: const ValueKey('money-consumption-add'),
          onPressed: () {
            final me = ref.read(myMemberProvider).value;
            if (me == null) return;
            unawaited(
                showConsumptionSheet(context, ref, subjectMemberId: me.id));
          },
          icon: const Icon(Icons.room_service_outlined),
          label: fitted(l10n.consumptionAdd),
        ),
    ];
  }

  static List<Widget> _purchaseButtons(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MoneyViewData data,
  ) {
    Widget fitted(String text) => fittedLabel(text);
    return [
      // #2567 — the payees of the purchase side, for those who manage the
      // money.
      if (data.suppliersOn && data.workspace != null)
        OutlinedButton.icon(
          key: const ValueKey('suppliers-button'),
          onPressed: () => context.push(Routes.moneySuppliers),
          icon: const Icon(Icons.storefront_outlined),
          label: fitted(l10n.bookRoleSuppliers),
        ),
      // #2573 — one document per purchase: the member's receipts and the
      // supplier bills.
      if (data.purchasesOn && data.workspace != null)
        OutlinedButton.icon(
          key: const ValueKey('purchases-button'),
          onPressed: () => showPurchasesSheet(
            context,
            data.workspace!.id,
            canCapture: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == purchaseManagePermission),
            canPay: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == purchasePayPermission),
            canDecide: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == purchaseDecidePermission),
            canOffset: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == purchaseOffsetPermission),
          ),
          icon: const Icon(Icons.shopping_cart_outlined),
          label: fitted(l10n.purchasesTitle),
        ),
      // #828, #3597 — a shared expense split over the members: it lives
      // with the expenses, for who issues the invoices its shares land on.
      if (data.expenseRepartitionOn &&
          ref
              .read(myPermissionsProvider)
              .any((p) => p.wireName == 'issueInvoices'))
        OutlinedButton.icon(
          key: const ValueKey('invoice-distribute-button'),
          onPressed: () => showExpenseRepartitionSheet(context, ref),
          icon: const Icon(Icons.call_split),
          label: fitted(l10n.repartitionAction),
        ),
      // #2569 — the lease the space holds as tenant, with its rent terms.
      if (data.premisesLeaseOn && data.workspace != null)
        OutlinedButton.icon(
          key: const ValueKey('premises-lease-button'),
          onPressed: () => showPremisesLeaseSheet(
            context,
            data.workspace!.id,
            currencyCode: data.currencyCode,
            canManage: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == leaseManagePermission),
            canMatch: ref
                .read(myPermissionsProvider)
                .any((p) => p.wireName == purchaseManagePermission),
          ),
          icon: const Icon(Icons.apartment_outlined),
          label: fitted(l10n.leaseTitle),
        ),
      // #2576 — the equipment the space bought, and the treatment of each piece.
      if (data.assetRegisterOn && data.workspace != null)
        EquipmentButton(
          workspaceId: data.workspace!.id,
          held: {for (final p in ref.read(myPermissionsProvider)) p.wireName},
        ),
      // #2568 — the rooms the space rents, for those who manage the plan.
      if (data.externalRoomsOn &&
          data.workspace != null &&
          ref
              .read(myPermissionsProvider)
              .any((p) => p.wireName == roomRentalManagePermission))
        RentedRoomsButton(
          workspaceId: data.workspace!.id,
          canMatch: ref
              .read(myPermissionsProvider)
              .any((p) => p.wireName == purchaseManagePermission),
        ),
    ];
  }

  /// #4655 — the owner, or an active co-owner: the legal identity is theirs, and the declarations theirs to file.
  static bool _actsAsOwner(MoneyViewData data) => data.member?.actsAsOwner ?? false;

  /// The accounting side's doors, for the accounting page: the books'
  /// periods, the accounting systems and their transfers, the bank
  /// statements. Each keeps the gate it had on the purchases page.
  static List<Widget> accountingDoors(
    BuildContext context,
    WidgetRef ref,
    MoneyViewData data,
  ) {
    final l10n = context.l10n;
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.wireName};
    bool has(List<String> any) =>
        (data.member?.isOwner ?? false) || any.any(held.contains);
    final owner = _actsAsOwner(data);
    Widget door(String key, IconData icon, String title, String route) =>
        ListTile(
          key: ValueKey(key),
          leading: Icon(icon),
          title: Text(title),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push(route),
        );
    return [
      // The export of the books is the register's: every format, one place.
      if (data.invoicingOn && has(['viewFinances', 'issueInvoices']))
        door('accounting-hub-export', Icons.file_download_outlined,
            l10n.invoiceAccountingExport, '/invoice-register'),
      // #4655 — the legal identity is the owner's (its route and the server's column guard).
      if (data.invoicingOn && owner)
        door('accounting-hub-identity', Icons.badge_outlined,
            l10n.legalIdentityTitle, '/legal-identity'),
      ...AccountingJournalsDoor.of(
        data,
        onKept: () => ref.invalidate(currentWorkspaceProvider),
      ),
      if (data.vatManagementOn && has(['manageBilling']))
        door('accounting-hub-vat', Icons.percent_outlined, l10n.vatTitle,
            '/vat'),
      if (data.invoicingOn &&
          data.vatDeclarationsOn &&
          // #4655 — the route's gate: the owner, or who reads the finances.
          (owner || has(['viewFinances'])))
        door('accounting-hub-vat-declarations', Icons.receipt_long_outlined,
            l10n.vatDeclTitle, '/vat-declarations'),
      if (data.numberSequencesOn && has(['manageBilling']))
        door('accounting-hub-sequences', Icons.pin_outlined,
            l10n.numberSequencesTitle, '/settings/number-sequences'),
      if (data.invoicingOn && has(['manageIntegrations']))
        door('accounting-hub-einvoice', Icons.cloud_upload_outlined,
            l10n.einvoiceConfigTitle, '/einvoice-config'),
      // #2365 — the closed periods of the books and the export log, for the
      // owner and those who read the finances or export.
      if (data.accountingPeriodsOn && data.workspace != null)
        BookPeriodsButton(
          workspaceId: data.workspace!.id,
          isOwner: data.member?.isOwner ?? false,
        ),
      // #2370 — the accounting systems the books go to and the transfers
      // that carried them, for those who read the finances, export or bill.
      if (data.accountingConnectorsOn &&
          data.workspace != null &&
          ref
              .read(myPermissionsProvider)
              .any((p) => accountingTransferReaders.contains(p.wireName)))
        AccountingTargetsButton(workspaceId: data.workspace!.id),
      // #2380 — the bank statements, for those who read the finances or
      // match payments.
      ?_bankButton(ref, data),
    ];
  }

  /// #3616 — the bank statements' sheet for the status tile, or null while
  /// the flag is off or the person reads no statement.
  static VoidCallback? bankDoor(
    BuildContext context,
    WidgetRef ref,
    MoneyViewData data,
  ) {
    final workspace = data.workspace;
    if (!data.bankImportOn || workspace == null) return null;
    final owner = data.member?.isOwner ?? false;
    final held = {for (final p in ref.read(myPermissionsProvider)) p.wireName};
    if (!owner && held.intersection(bankStatementReaders).isEmpty) return null;
    return bankStatementsDoor(
      context,
      workspaceId: workspace.id,
      currency: workspace.currencyCode,
      canMatch: owner || held.contains(bankMatchPermission),
      canReconcile: owner || held.contains(bankReconcilePermission),
    );
  }

  /// The bank statements' door, or null while the flag is off or the
  /// person reads no statement; its doors to match and reconcile follow
  /// the person's rights.
  static Widget? _bankButton(WidgetRef ref, MoneyViewData data) {
    final workspace = data.workspace;
    if (!data.bankImportOn || workspace == null) return null;
    final owner = data.member?.isOwner ?? false;
    final held = {for (final p in ref.read(myPermissionsProvider)) p.wireName};
    if (!owner && held.intersection(bankStatementReaders).isEmpty) return null;
    return BankStatementsButton(
      workspaceId: workspace.id,
      currency: workspace.currencyCode,
      canMatch: owner || held.contains(bankMatchPermission),
      canReconcile: owner || held.contains(bankReconcilePermission),
    );
  }
}

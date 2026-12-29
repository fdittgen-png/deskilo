// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2577 C1 — what the space buys, on a page of its own: the purchase side
// (a member's own expense, the documents to review, suppliers, the lease,
// equipment, rented rooms, the books' periods). The sales side is the Sales
// group of the menu since #3614. It opens the EXISTING sheets and screens
// with the gates the Money tab uses; nothing here decides money, and a door
// the person may not use is absent.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/shortcuts/shortcut_scope.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../providers/purchase_providers.dart';
import '../till_drawer/till_bills_screen.dart' show TillBillsNotice;
import '../widgets/add_purchase_button.dart';
import '../widgets/linked_invoice_open.dart';
import 'accounting_status.dart';
import 'money_action_set.dart';
import 'money_view_data.dart';
import 'purchases_desk.dart';

/// `/money/purchases` — the purchase side, for the person's own expenses
/// and, for those who manage them, the space's.
class PurchasesHubScreen extends ConsumerWidget {
  const PurchasesHubScreen({super.key, this.opensInvoice});

  /// The delivered invoice to open over the page, for a person who came to take it over.
  final String? opensInvoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final data = MoneyViewData.gates(ref);
    final doors = MoneyActionSet.purchaseDoors(context, ref, data);
    final add = AddPurchaseButton(
      key: const ValueKey('purchases-hub-own-expense'),
      currency: data.currency,
      workspaceId: data.workspace?.id,
      bills: MoneyActionSet.canCaptureBills(ref, data),
    );
    // #3615 — at the desk the page opens on the purchases table, the
    // document beside it; the other doors stand above it.
    if (data.workspace case final workspace?
        when data.purchasesOn &&
            WindowClass.of(context).index >= WindowClass.expanded.index) {
      return ShortcutScope(
        handlers: {AppShortcutId.newRecord: () => add.open(context, ref)},
        child: Scaffold(
          appBar: AppBar(leading: PageBackButton.fallback(context),
            title: PageTitle(l10n.hubPurchasesTitle),
            actions: [
              add,
              HelpDot(l10n.hubPurchasesTitle, anchor: MoneyHelpAnchor.moneyPurchases),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // several of them scroll in their own part, so that the table keeps the page
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 4),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: LinkedInvoicesWaiting(workspaceId: workspace.id, opens: opensInvoice),
                ),
              ),
              TillBillsNotice(workspaceId: workspace.id),
              Expanded(
                child: PurchasesDesk(
                  workspaceId: workspace.id,
                  held: MoneyViewData.purchasePermissionNames(ref),
                  doors: [
                    for (final d in doors)
                      if (d.key != const ValueKey('purchases-button')) d,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.hubPurchasesTitle),
        actions: [
          HelpDot(l10n.hubPurchasesTitle, anchor: MoneyHelpAnchor.moneyPurchases),
        ],
      ),
      body: ListView(
        key: const ValueKey('purchases-hub'),
        padding: AppSpacing.mdAll,
        children: [
          // #4097 — the purchases could not be read, or may not be: said
          // here with Try again, not left to read as an empty list.
          if (data.workspace case final workspace? when data.purchasesOn)
            if (ref.watch(purchasesProvider(workspace.id))
                case AsyncValue(hasValue: false, :final Object error)) ...[
              ReadFailureBanner(
                error: error,
                onRetry: () => ref.invalidate(purchasesProvider(workspace.id)),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          if (data.workspace case final workspace? when data.purchasesOn) ...[
            LinkedInvoicesWaiting(workspaceId: workspace.id, opens: opensInvoice),
            TillBillsNotice(workspaceId: workspace.id),
          ],
          // A member's own outlay, whatever else they may manage.
          // #2577 C2 — one way in: who paid decides the form.
          add,
          for (final door in doors) ...[
            const SizedBox(height: AppSpacing.sm),
            door,
          ],
        ],
      ),
    );
  }
}

/// `/money/cash` — recorded money in and out, and what is still to pay;
/// never a bank balance (matching a statement is #2380's).
class CashHubScreen extends ConsumerWidget {
  const CashHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final doors = MoneyActionSet.cashDoors(
      context,
      ref,
      MoneyViewData.gates(ref),
    );
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.hubCashTitle),
        actions: [HelpDot(l10n.hubCashTitle, anchor: MoneyHelpAnchor.moneyCash)],
      ),
      body: ListView(
        key: const ValueKey('cash-hub'),
        padding: AppSpacing.mdAll,
        children: [
          Text(
            l10n.biCashNotBankBalance,
            key: const ValueKey('cash-hub-recorded'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          // #3627 — at the desk the doors are a grid of cards; no figure is
          // read here, so none is shown.
          if (WindowClass.of(context).index >= WindowClass.expanded.index)
            DashboardGrid(
              minTileWidth: KitMetrics.doorMinWidth,
              children: [for (final door in doors) Card(child: door)],
            )
          else
            ...doors,
        ],
      ),
    );
  }
}

/// `/money/accounting` — everything the books and the tax need, in one
/// place: the export and import of the books, the accounting systems, the
/// bank statements, the periods, the VAT and the legal identity. Each door
/// opens the screen or sheet it always opened, with its own gate.
class AccountingHubScreen extends ConsumerWidget {
  const AccountingHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = MoneyViewData.gates(ref);
    final doors = MoneyActionSet.accountingDoors(context, ref, data);
    return Scaffold(
      appBar: pageBar(context, title: context.l10n.hubAccountingTitle),
      body: ListView(
        key: const ValueKey('accounting-hub'),
        padding: AppSpacing.mdAll,
        children: [
          Text(
            context.l10n.hubAccountingSubtitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          // #3616 — the books open on their status; each tile opens its page.
          if (data.workspace case final workspace?) ...[
            AccountingStatusGrid(
              workspaceId: workspace.id,
              isOwner: data.member?.isOwner ?? false,
              bankDoor: MoneyActionSet.bankDoor(context, ref, data),
              shown: (
                periods: data.accountingPeriodsOn,
                vat: data.invoicingOn && data.vatDeclarationsOn,
                // #4866 — the card opens the sequences: shown as their door is.
                numbers: data.numberSequencesOn &&
                    ((data.member?.isOwner ?? false) ||
                        data.permissionNames.contains('manageBilling')),
              ),
            ),
            // #4066 — the doors follow the Reference block.
            const SizedBox(height: AppSpacing.sm),
          ],
          for (final door in doors) ...[
            door,
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

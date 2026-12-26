// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- what a person may create, declared once: the search window offers
// it as actions (#3610) and the Overview's "New" menu lists it. Each opens its
// own feature's sheet.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/list_detail_route.dart' show openRecordFrom;
import '../core/navigation/routes.dart';
import '../features/money/presentation/widgets/billing_customer_opener.dart';
import '../features/money/presentation/widgets/new_invoice_choice.dart';
import '../features/money/presentation/widgets/new_supplier.dart' show NewSupplierFlow;
import '../features/money/presentation/widgets/purchase_dialogs.dart';
import '../features/money/presentation/widgets/purchase_order_sheet.dart';
import '../features/money/presentation/widgets/recurring_cost_form.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/workspace/domain/invite_uri.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/invite_sheet.dart';
import '../features/workspace/providers/overview_new_actions.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';
import 'address_party.dart';
import 'record_rights.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// What this person may create, read through [ref]: each line asks for the functions and the right the button on its own
/// list page asks for. [appRef] refreshes what a saved record changes, once its sheet has closed.
List<NewAction> createActions(BuildContext context, WidgetRef ref, {required WidgetRef appRef}) {
  final l10n = context.l10n;
  final workspace = ref.watch(currentWorkspaceProvider).value;
  final who = (
    l10n: l10n,
    features: ref.watch(enabledFeaturesSyncProvider),
    rights: ref.watch(myPermissionsProvider),
    workspaceId: workspace?.id,
  );
  return [
    ..._saleActions(who, appRef),
    ..._purchaseActions(who, appRef),
    ..._recordActions(who, appRef),
    if (workspace != null && who.rights.any({_P.manageMembers, _P.manageConfiguration}.contains))
      _action(
        'invite',
        l10n.searchActionInvite,
        l10n.searchWordsActionInvite,
        (at) => unawaited(showInviteSheet(at, workspace: workspace, role: InviteRole.user)),
      ),
  ];
}

/// Who asks what may be created: their language, the functions and the rights that count, and the business open now.
typedef _Who = ({
  AppLocalizations l10n,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> rights,
  String? workspaceId,
});

/// The line [id] called [label], with the everyday [words] the search finds it by.
NewAction _action(String id, String label, String words, void Function(BuildContext at) run) =>
    NewAction(id: id, label: label, words: words, run: run);

/// Whom the page the person is on is about. Asked of the router: [at] may be the context of a window over the page.
AddressParty? _partyOf(BuildContext at) => addressParty(GoRouter.of(at).state.uri);

/// What is sold: an invoice, a quote, a sales order.
List<NewAction> _saleActions(_Who who, WidgetRef appRef) {
  final (:l10n, :features, :rights, workspaceId: _) = who;
  if (!rights.contains(_P.issueInvoices)) return const [];
  return [
    if (features.contains(_F.invoicing))
      _action(
        'new-invoice',
        l10n.invoiceCreate,
        l10n.searchWordsActionNewInvoice,
        (at) => unawaited(NewInvoiceOpener(appRef).open(at, customerId: _partyOf(at)?.customer)),
      ),
    if (features.contains(_F.customerQuotes))
      _action(
        'new-quote',
        l10n.quotesNew,
        l10n.searchWordsActionNewQuote,
        (at) => at.go(Routes.moneyQuoteNewFor(_partyOf(at)?.customer)),
      ),
    if (features.contains(_F.salesOrders))
      _action(
        'new-order',
        l10n.ordersNewSales,
        l10n.searchWordsActionNewOrder,
        (at) => at.go(Routes.moneyOrderNewFor(_partyOf(at)?.customer)),
      ),
  ];
}

/// What is bought: a bill, and an order to a supplier.
List<NewAction> _purchaseActions(_Who who, WidgetRef appRef) {
  final (:l10n, :features, :rights, :workspaceId) = who;
  if (workspaceId == null || !features.contains(_F.purchases) || !rights.contains(_P.managePurchases)) return const [];
  return [
    _action('new-purchase', l10n.searchActionNewPurchase, l10n.searchWordsActionNewPurchase, (at) async {
      final saved = await showPurchaseBillDialog(at, workspaceId);
      if ((saved ?? false) && at.mounted) appRef.invalidate(purchasesProvider(workspaceId));
    }),
    if (features.contains(_F.purchaseOrders))
      _action(
        'new-purchase-order',
        l10n.stockEmptyOrder,
        l10n.searchWordsActionNewPurchaseOrder,
        (at) => unawaited(
          PurchaseOrderSheet(at, appRef).open(workspaceId: workspaceId, supplierId: _partyOf(at)?.supplier),
        ),
      ),
    if (features.contains(_F.scheduledExpenses))
      _action(
        'new-recurring-cost',
        l10n.recurringCostNew,
        l10n.searchWordsActionNewRecurringCost,
        (at) => unawaited(RecurringCostFlow(appRef).add(at, supplierId: _partyOf(at)?.supplier)),
      ),
  ];
}

/// The records the documents name: a customer, a supplier, an item, a project.
List<NewAction> _recordActions(_Who who, WidgetRef appRef) {
  final (:l10n, :features, :rights, :workspaceId) = who;
  if (workspaceId == null) return const [];
  return [
    if (mayAddCustomer(features, rights))
      _action(
        'new-customer',
        l10n.documentCustomerNew,
        l10n.searchWordsActionNewCustomer,
        (at) => unawaited(BillingCustomerFlow(appRef, workspaceId: workspaceId).edit(at)),
      ),
    if (mayAddSupplier(features, rights))
      _action('new-supplier', l10n.projectsNewSupplier, l10n.searchWordsActionNewSupplier, (at) async {
        final id = await NewSupplierFlow(appRef, workspaceId: workspaceId).add(at);
        if (id != null && at.mounted) openRecordFrom(at, '${Routes.moneySuppliers}/${Uri.encodeComponent(id)}');
      }),
    // pushed: the form also opens for whoever already stands on the list
    if (mayAddItem(features, rights))
      _action('new-item', l10n.stockItemNewTitle, l10n.searchWordsActionNewItem, (at) => unawaited(at.push(Routes.stockItemsAdd))),
    if (features.contains(_F.standaloneInvoicing) && rights.contains(_P.issueInvoices))
      _action('new-project', l10n.projectsNew, l10n.searchWordsActionNewProject, (at) => unawaited(at.push(Routes.moneyProjectsAdd))),
    if (features.containsAll({_F.standaloneInvoicing, _F.projectTime}) && rights.contains(_P.recordProjectTime))
      _action('member-time', l10n.memberTimeRecord, l10n.searchWordsMemberTime, (at) => unawaited(at.push(Routes.memberTime))),
  ];
}

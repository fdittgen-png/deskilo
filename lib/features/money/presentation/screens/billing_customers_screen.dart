// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the billing customers on a screen of their own (`/money/customers`):
// the people and businesses the business invoices, with or without an account,
// as a table at the desk and cards on a phone. A customer opens as a record
// everyone the page admits may read: beside the table on a large window, as the
// page below it (the bar then leads back to the list). The record has no address
// of its own: it is kept by the page, so a window dragged narrow and wide again
// keeps it open. The add and edit doors need `manageBillingCustomers`. A list
// that could not be read says so: it is never shown as "no customers".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/sales_policy_providers.dart';
import '../widgets/billing_customer_record.dart';
import '../widgets/billing_customer_sheet.dart';
import '../widgets/billing_customers_table.dart';
import 'money_view_data.dart';

class BillingCustomersScreen extends ConsumerStatefulWidget {
  const BillingCustomersScreen({super.key});

  @override
  ConsumerState<BillingCustomersScreen> createState() =>
      _BillingCustomersScreenState();
}

class _BillingCustomersScreenState
    extends ConsumerState<BillingCustomersScreen> {
  /// The customer whose record is open, by its id; null when none is.
  String? _open;

  void _close() => setState(() => _open = null);

  /// Opens the editor of [existing], or of a new customer.
  Future<void> _edit(String workspaceId, BillingParty? existing, {required bool canSetCapacity}) async {
    final commands = ref.read(billingCustomerCommandProvider);
    final groups = await commands.groups.offered(workspaceId);
    if (!mounted) return;
    final gates = MoneyViewData.gates(ref);
    final saved = await showBillingCustomerSheet(
      context,
      commands: commands,
      business: (id: workspaceId, country: gates.workspace?.countryCode ?? ''),
      existing: existing,
      // how the customer usually pays: only an order reads it
      may: (
        capacity: canSetCapacity,
        vatLookup: gates.customerLookupOn,
        paymentMethod: gates.salesOrdersOn,
        partialDelivery: gates.salesOrdersOn && gates.goodsDeliveryOn,
        groups: groups,
      ),
      // #4639 -- a record refused as changed or gone is read again
      onStale: () => ref.invalidate(billingCustomersProvider(workspaceId)),
    );
    if (saved && mounted) {
      ref
        ..invalidate(billingCustomersProvider(workspaceId))
        ..invalidate(partialDeliveryProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canManage = MoneyViewData.mayManageBillingCustomers(ref);
    final canSetCapacity = MoneyViewData.mayIssueInvoices(ref);
    final customers = workspace == null
        ? null
        : ref.watch(billingCustomersProvider(workspace.id));
    final open = customers?.value
        ?.where((p) => p.subjectId == _open)
        .firstOrNull; // empty-ok: a customer no longer in the list closes its record
    // Below a large window the open record is the page: its bar leads back.
    final asPage = open != null && !recordBesideList(context);
    final add = canManage && workspace != null && !asPage
        ? () => _edit(workspace.id, null, canSetCapacity: canSetCapacity)
        : null;
    const addKey = ValueKey('billing-customer-add');
    // On a phone the worded main action has no room beside the title: it stands in the bar under the thumb.
    final addBelow = WindowClass.of(context) == WindowClass.compact;
    final help = HelpDot(
      l10n.billingCustomersTitle,
      anchor: MoneyHelpAnchor.moneyBillingCustomers,
    );
    return PopScope(
      // the platform's Back closes a record shown as the page before it leaves the page
      canPop: !asPage,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: asPage
            ? AppBar(
                leading: BackButton(
                  key: const ValueKey('billing-customer-back'),
                  onPressed: _close,
                ),
                title: PageTitle(l10n.billingCustomersTitle),
                actions: [help],
              )
            : pageBar(
                context,
                title: l10n.billingCustomersTitle,
                actions: [
                  if (add != null && !addBelow)
                    pageBarAction(
                      key: addKey,
                      label: l10n.billingCustomersAdd,
                      onPressed: add,
                    ),
                  help,
                ],
              ),
        bottomNavigationBar: add != null && addBelow
            ? BottomActionBar(
                actions: [
                  FilledButton(
                    key: addKey,
                    onPressed: add,
                    child: Text(l10n.billingCustomersAdd),
                  ),
                ],
              )
            : null,
        body: workspace == null || customers == null
            ? MoneyViewData.workspaceStandIn(ref)
            : _Customers(
                workspaceId: workspace.id,
                customers: customers,
                open: open,
                asPage: asPage,
                canManage: canManage,
                onOpen: (id) => setState(() => _open = id),
                onClose: _close,
                onEdit: (p) => _edit(workspace.id, p, canSetCapacity: canSetCapacity),
              ),
      ),
    );
  }
}

/// The customers' table with the [open] record: beside it on a large window,
/// over it as the page ([asPage]) below.
class _Customers extends ConsumerWidget {
  const _Customers({
    required this.workspaceId,
    required this.customers,
    required this.open,
    required this.asPage,
    required this.canManage,
    required this.onOpen,
    required this.onClose,
    required this.onEdit,
  });

  final String workspaceId;
  final AsyncValue<List<BillingParty>> customers;
  final BillingParty? open;
  final bool asPage;
  final bool canManage;
  final ValueChanged<String> onOpen;
  final VoidCallback onClose;
  final ValueChanged<BillingParty> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #4168 — the live link of each customer to the business it is.
    final links = {
      for (final l
          in ref.watch(billingPartyLinksProvider(workspaceId)).value ??
              const <BillingPartyLink>[])
        if (l.isLive) l.subjectId: l,
    };
    Widget record(BillingParty p, {VoidCallback? onClose}) =>
        BillingCustomerRecord(
          workspaceId: workspaceId,
          customer: p,
          link: links[p.subjectId],
          canManage: canManage,
          onEdit: () => onEdit(p),
          onClose: onClose,
        );
    final shown = open;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The list stays built under a record shown as the page: what was typed in its filter and where it was
        // scrolled to are there on the way back.
        Offstage(
          offstage: asPage,
          child: ExcludeFocus(
            excluding: asPage,
            child: ListDetailScaffold(
              id: 'billing-customers',
              paneStore: ref.watch(paneWidthStoreProvider),
              list: AsyncReadBody(
                value: customers,
                isEmpty: (all) => all.isEmpty,
                refusal: (error) => error is BillingCustomerRefusal
                    ? l10n.billingCustomerNotAllowed
                    : null,
                retryKey: const ValueKey('billing-customers-retry'),
                onRetry: () =>
                    ref.invalidate(billingCustomersProvider(workspaceId)),
                data: (all) => BillingCustomersTable(
                  customers: all,
                  links: {
                    for (final link in links.values) link.subjectId: link.state,
                  },
                  onOpen: onOpen,
                  canAdd: canManage,
                ),
              ),
              selected: asPage ? null : shown?.subjectId,
              onClose: onClose,
              // the pane may outlive its record by the frames of its closing
              detail: (context, id) => shown == null || shown.subjectId != id
                  ? const SizedBox.shrink()
                  : record(shown, onClose: onClose),
            ),
          ),
        ),
        if (asPage && shown != null) Positioned.fill(child: record(shown)),
      ],
    );
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer's record says of the business with it, linked or not: what it owes, its open orders, and New.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_order.dart';
import '../../domain/customer_statement.dart';
import '../../providers/customer_order_providers.dart';
import '../invoicing/invoicing_customer_actions.dart' show customersPath;
import '../invoicing/invoicing_reads.dart';
import '../orders/order_text.dart';
import '../screens/money_view_data.dart';
import 'new_invoice_choice.dart';

/// What [customer] owes, how many of its orders are open, and the way to a new quote, order or invoice of it. Each part
/// stands only for who may use it and while its feature is on; with none of them there is nothing.
class CustomerFiguresSection extends ConsumerWidget {
  const CustomerFiguresSection({required this.workspaceId, required this.customer, super.key});

  final String workspaceId;
  final BillingParty customer;

  String get _id => customer.subjectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gates = MoneyViewData.gates(ref);
    final reads = MoneyViewData.mayReadCustomerMoney(ref);
    final choices = _choices(context, ref, gates);
    final parts = [
      if (reads && gates.invoicingOn) _owes(context, ref),
      if (reads && gates.salesOrdersOn) _orders(context, ref),
      if (choices.isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ChoiceMenuButton<void>(
            key: const ValueKey('customer-new'),
            choices: () => choices,
            tooltip: l10n.customerFiguresNew,
            child: _NewFace(label: l10n.customerFiguresNew),
          ),
        ),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('customer-figures'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(l10n.customerFiguresTitle, style: Theme.of(context).textTheme.titleSmall),
        ...parts,
      ],
    );
  }

  /// What the customer owes, each currency for itself; it opens the account, which holds the invoices behind it.
  Widget _owes(BuildContext context, WidgetRef ref) => AsyncReadBody.part(
    value: ref.watch(customerStatementProvider(_id)),
    retryKey: const ValueKey('customer-figure-owes-retry'),
    onRetry: () => ref.invalidate(customerStatementProvider(_id)),
    data: (statement) => _Figure(
      name: 'customer-figure-owes',
      label: context.l10n.customerPageOwes,
      values: _owed(context, statement),
      opens: () => openRecordOver(context, '$customersPath/${Uri.encodeComponent(_id)}'),
    ),
  );

  /// The amounts still due as the account shows them; where the business is the one who owes, the amount says so.
  List<String> _owed(BuildContext context, CustomerStatement statement) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amounts = [
      for (final c in statement.currencies)
        if (c.stillDueCents < 0)
          l10n.invoicingYouOwe(format.moneyIn(c.currency).formatMinor(-c.stillDueCents))
        else if (c.stillDueCents > 0)
          format.moneyIn(c.currency).formatMinor(c.stillDueCents),
    ];
    return amounts.isEmpty ? [l10n.customerPageNothingOwed] : amounts;
  }

  /// How many orders of the customer are neither invoiced nor cancelled; it opens the orders of this customer.
  Widget _orders(BuildContext context, WidgetRef ref) => AsyncReadBody.part(
    value: ref.watch(customerOrdersProvider(workspaceId)),
    retryKey: const ValueKey('customer-figure-orders-retry'),
    onRetry: () => ref.invalidate(customerOrdersProvider(workspaceId)),
    refusal: (error) => error is OrderRefusal ? orderRefusalText(context.l10n, error) : null,
    data: (read) => _Figure(
      name: 'customer-figure-orders',
      label: context.l10n.customerFiguresOrders,
      values: ['${read.orders.where((o) => o.subjectId == _id && o.openForActions).length}'],
      opens: () => unawaited(context.push(Routes.forCustomer(Routes.moneyOrders, _id))),
    ),
  );

  /// The new documents the person may write for this customer; an archived customer gets none.
  List<MenuChoice<void>> _choices(BuildContext context, WidgetRef ref, MoneyViewData gates) {
    if (!MoneyViewData.mayIssueInvoices(ref) || customer.archived) return const [];
    final l10n = context.l10n;
    return [
      if (gates.customerQuotesOn)
        MenuChoice(
          key: const ValueKey('customer-new-quote'),
          label: l10n.quoteNewTitle,
          onChosen: () => unawaited(context.push(Routes.forCustomer(Routes.moneyQuoteNew, _id))),
        ),
      if (gates.salesOrdersOn)
        MenuChoice(
          key: const ValueKey('customer-new-order'),
          label: l10n.ordersNew,
          onChosen: () => unawaited(context.push(Routes.forCustomer(Routes.moneyOrderNew, _id))),
        ),
      // a customer the business only invoices has no month to bill: its invoice is one for goods or services
      if (gates.invoicingOn && (gates.itemisedInvoicesOn || !customer.isCustomerOnly))
        MenuChoice(
          key: const ValueKey('customer-new-invoice'),
          label: l10n.invoiceCreate,
          onChosen: () =>
              unawaited(NewInvoiceOpener(ref).openFor(context, _id, customerOnly: customer.isCustomerOnly)),
        ),
    ];
  }
}

/// One figure of a customer: what it is, its values each on a line of its own, and what a press opens.
class _Figure extends StatelessWidget {
  const _Figure({required this.name, required this.label, required this.values, required this.opens});

  /// What the line is called where it is tapped by name.
  final String name;
  final String label;
  final List<String> values;

  /// Opens what stands behind the figure.
  final VoidCallback opens;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey(name),
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final value in values) Text(value, style: Theme.of(context).textTheme.titleMedium)],
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: opens,
  );
}

/// The face of New: a word with an arrow, as tall as a finger needs.
class _NewFace extends StatelessWidget {
  const _NewFace({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [const Icon(Icons.add), const SizedBox(width: AppSpacing.sm), Text(label), const Icon(Icons.arrow_drop_down)],
    ),
  );
}

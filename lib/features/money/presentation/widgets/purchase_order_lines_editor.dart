// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a purchase order being typed: rows of a table where the pane is wide enough, a card per line on a phone.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/item_offer.dart';
import '../screens/money_view_data.dart';
import 'purchase_order_form.dart';
import 'purchase_order_line_fields.dart';

/// The lines of [form], and "Add a line" under them.
class PurchaseOrderLinesEditor extends StatelessWidget {
  const PurchaseOrderLinesEditor({required this.form, required this.asTable, required this.refresh, super.key});

  final PurchaseOrderForm form;

  /// Whether a line is a row; else it is a card.
  final bool asTable;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < form.lines; i++) ...[
        if (asTable)
          PurchaseOrderLineRow(line: PurchaseOrderLineFields(form: form, index: i, refresh: refresh))
        else
          PurchaseOrderLineCard(line: PurchaseOrderLineFields(form: form, index: i, refresh: refresh)),
        const FormGap(),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('purchase-order-add-line'),
          onPressed: form.takesMoreLines
              ? () {
                  form.addLine();
                  refresh();
                }
              : null,
          icon: const Icon(Icons.add),
          label: Text(context.l10n.purchaseOrderAddLine),
        ),
      ),
      if (ItemOffer.notBought(form.items) case final count when count > 0) PurchaseOrderNotBought(count: count),
    ],
  );
}

/// "2 items are not bought": why an item may be missing from the choices of the lines, with the way to the items for
/// whoever may see them. The order stays open under them.
class PurchaseOrderNotBought extends ConsumerWidget {
  const PurchaseOrderNotBought({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      key: const ValueKey('purchase-order-not-bought'),
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // starts where the sign of "Add a line" above it starts
        Padding(
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
          child: Text(context.l10n.purchaseOrderItemsNotBought(count), style: Theme.of(context).textTheme.bodySmall),
        ),
        if (MoneyViewData.maySeeItems(ref))
          TextButton(
            key: const ValueKey('purchase-order-not-bought-items'),
            onPressed: () => unawaited(context.push(Routes.stockItems)),
            child: Text(context.l10n.stockItemsTitle),
          ),
      ],
    );
  }
}

/// A line as a row: item, quantity, unit, price, VAT and total beside each other, what belongs to them under the row. The column
/// of the VAT is there while any line of the order has a rate to pick.
class PurchaseOrderLineRow extends StatelessWidget {
  const PurchaseOrderLineRow({required this.line, super.key});

  final PurchaseOrderLineFields line;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey('purchase-order-line-${line.index}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Expanded(flex: 5, child: line.itemAndVariant(context)),
          Expanded(flex: 2, child: line.quantity(context)),
          Expanded(flex: 3, child: line.unit(context)),
          Expanded(flex: 3, child: line.price(context)),
          if (line.form.asksAnyVat) Expanded(flex: 3, child: line.asksVat ? line.vat(context) : const SizedBox.shrink()),
          Expanded(flex: 2, child: line.total(context)),
          line.remove(context),
        ],
      ),
      line.notes(context),
    ],
  );
}

/// A line as a card: the item over the whole width, then two fields beside each other.
class PurchaseOrderLineCard extends StatelessWidget {
  const PurchaseOrderLineCard({required this.line, super.key});

  final PurchaseOrderLineFields line;

  /// Two fields of the line beside each other.
  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [Expanded(child: a), Expanded(child: b)],
  );

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey('purchase-order-line-${line.index}'),
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(context.l10n.purchaseOrderLine('${line.index + 1}'), style: Theme.of(context).textTheme.titleSmall),
              ),
              line.total(context),
              line.remove(context),
            ],
          ),
          const FormGap.small(),
          line.itemAndVariant(context),
          const FormGap(),
          _pair(line.quantity(context), line.unit(context)),
          const FormGap(),
          if (line.asksVat) _pair(line.price(context), line.vat(context)) else line.price(context),
          line.notes(context),
        ],
      ),
    ),
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of an order, each once: what was ordered, what came of it, what is in stock and what it costs, then the VAT
// and the total; no VAT for an order that names none in a business that charges none. A table where its columns fit, else one card per
// line.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import 'purchase_goods_again.dart';
import 'purchase_labels.dart';

/// The least width of a column of figures; the item takes [_itemShare] of them.
// content-fit: an amount of four digits, or "2 pieces", under a heading of two lines
const double _figureWidth = 76;
const int _itemShare = 2;

/// What stands for a figure a line does not have: goods of no stock item have nothing in stock.
const String _none = '–';

/// One column: its heading and what it says of a line.
typedef _Column = ({String label, Widget Function(PurchaseOrderLine line) cell});

/// The lines of [order] with their quantities and prices, its VAT and its total.
class PurchaseOrderLines extends ConsumerWidget {
  const PurchaseOrderLines({required this.order, this.inStock, super.key});

  final PurchaseOrder order;

  /// What is in stock of each line, by its number; null: the column is not shown (not readable here, or not read).
  final Map<int, Widget>? inStock;

  /// Whether the order can have brought goods: a draft, and an order cancelled before anything came, say nothing of it.
  bool get _delivers => switch (order.state) {
    PurchaseOrderState.draft => false,
    PurchaseOrderState.cancelled => order.lines.any((l) => l.receivedQuantity > ExactQuantity.zero),
    _ => true,
  };

  /// The columns after the item; the prices are before VAT where the order speaks of it ([withVat]) and has it in none of them, else
  /// what is paid. Where only some prices have the VAT in them, each says which one it is.
  List<_Column> _columns(BuildContext context, {required bool withVat}) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(order.currency);
    final gross = order.lines.where((l) => l.priceGross).length;
    final mixed = gross > 0 && gross < order.lines.length;
    String price(PurchaseOrderLine l) => switch (money.formatMinor(l.unitPriceCents)) {
      final amount when mixed => l.priceGross ? l10n.rosterPriceVat(amount) : l10n.purchaseOrderPriceNet(amount),
      final amount => amount,
    };
    Widget quantity(PurchaseOrderLine l, ExactQuantity q) => Text(purchaseQuantityInUnit(l10n, format, q, l.unit));
    return [
      (label: l10n.purchaseOrderColumnOrdered, cell: (l) => quantity(l, l.ordered)),
      if (_delivers) ...[
        (label: l10n.purchaseOrderColumnReceived, cell: (l) => quantity(l, l.receivedQuantity)),
        (label: l10n.purchaseOrderReceiveRejected, cell: (l) => _refused(context, l, quantity(l, l.rejectedQuantity))),
        if (inStock case final goods?)
          (label: l10n.purchaseOrderColumnInStock, cell: (l) => goods[l.lineNo] ?? const Text(_none)),
      ],
      (
        label: switch (withVat) {
          true when mixed => l10n.reportColUnitPrice,
          true when gross == 0 => l10n.purchaseOrderColumnPrice,
          _ => l10n.purchaseOrderColumnPriceWithTax,
        },
        cell: (l) => Text(price(l)),
      ),
      (label: withVat ? l10n.purchaseOrderColumnTotal : l10n.purchasesGross, cell: (l) => Text(money.formatMinor(l.netCents))),
    ];
  }

  /// The refused [quantity] of the line [l], and below it how much of it still comes again.
  Widget _refused(BuildContext context, PurchaseOrderLine l, Widget quantity) => l.stillComesAgain > ExactQuantity.zero
      // each text on the side its table or card gives it: the figures of a table end alike, those of a card start alike
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [quantity, PurchaseLineComesAgain(line: l)])
      : quantity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(order.currency);
    final withVat = order.statesVat || ref.watch(businessChargesVatProvider);
    final columns = _columns(context, withVat: withVat);
    // larger text needs wider columns, so the cards come sooner
    final least = MediaQuery.textScalerOf(context).scale(_figureWidth * (_itemShare + columns.length));
    return Column(
      key: ValueKey('purchase-order-lines-${order.reference}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= least ? _table(context, columns) : _cards(context, columns),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (withVat) LabeledRow(label: l10n.purchaseOrderSummaryVat, value: money.formatMinor(order.vatCents)),
        LabeledRow(label: l10n.purchasesTotal, value: money.formatMinor(order.totalCents)),
      ],
    );
  }

  /// The words of the line [l] and, where the supplier's code is left out for being one of several, what to write into them.
  Widget _item(BuildContext context, PurchaseOrderLine l, {TextStyle? style}) {
    final words = Text(l.text, style: style, textAlign: TextAlign.start);
    if (!l.severalCodes) return words;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        words,
        Text(
          context.l10n.purchaseOrderLineSayWhich,
          key: ValueKey('purchase-order-say-which-${l.lineNo}'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          textAlign: TextAlign.start,
        ),
      ],
    );
  }

  /// A row per line under the headings, the figures at the end of their columns.
  Widget _table(BuildContext context, List<_Column> columns) {
    final theme = Theme.of(context);
    Widget cell(Widget child, {bool figure = true}) => Expanded(
      flex: figure ? 1 : _itemShare,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
        child: Align(alignment: figure ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart, child: child),
      ),
    );
    return DefaultTextStyle.merge(
      textAlign: TextAlign.end,
      child: Column(
        children: [
          Row(
            children: [
              cell(
                Text(context.l10n.expenseSupplyItem, style: theme.textTheme.labelMedium, textAlign: TextAlign.start),
                figure: false,
              ),
              for (final c in columns) cell(Text(c.label, style: theme.textTheme.labelMedium)),
            ],
          ),
          for (final l in order.lines) ...[
            const Divider(height: 1),
            Row(
              key: ValueKey('purchase-order-line-${order.reference}-${l.lineNo}'),
              children: [
                cell(_item(context, l), figure: false),
                for (final c in columns) cell(c.cell(l)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// A card per line: its item, then each figure after its heading.
  Widget _cards(BuildContext context, List<_Column> columns) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        for (final l in order.lines)
          Card(
            key: ValueKey('purchase-order-line-${order.reference}-${l.lineNo}'),
            margin: EdgeInsets.zero,
            child: Padding(
              padding: AppSpacing.mdAll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _item(context, l, style: theme.titleSmall),
                  for (final c in columns)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Row(
                        spacing: AppSpacing.sm,
                        children: [
                          Expanded(child: Text(c.label, style: theme.bodySmall)),
                          Flexible(child: c.cell(l)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

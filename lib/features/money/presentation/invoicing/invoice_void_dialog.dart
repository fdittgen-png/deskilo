// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before an invoice is marked erroneous. When goods of it are with the customer, each line is asked whether they
// are back, and the button waits for every answer; without goods it is the plain question.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/goods_with_customer_providers.dart';
import '../goods_with_customer_section.dart' show goodsAmount;

/// What the person confirmed: the answers for the goods, null where nothing was asked.
typedef InvoiceVoidChoice = ({GoodsAnswers? goods});

/// Asks whether [invoice] is marked erroneous; closes with an [InvoiceVoidChoice], or with null when it is not.
class InvoiceVoidDialog extends ConsumerStatefulWidget {
  const InvoiceVoidDialog({super.key, required this.invoice});

  final Invoice invoice;

  @override
  ConsumerState<InvoiceVoidDialog> createState() => _InvoiceVoidDialogState();
}

class _InvoiceVoidDialogState extends ConsumerState<InvoiceVoidDialog> {
  /// What the person chose, by line; a line they did not touch has what is chosen beforehand.
  final GoodsAnswers _chosen = {};

  /// The answer of [line] as it stands; null while there is none.
  GoodsWhere? _answer(GoodsWithCustomer line) => _chosen[line.lineId] ?? line.presumed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final invoice = widget.invoice;
    final key = (workspaceId: invoice.workspaceId, invoiceId: invoice.id);
    // an invoice that sold no goods asks nothing and reads nothing
    final read = goodsLinesOf(invoice.lines).isEmpty
        ? const AsyncData<List<GoodsWithCustomer>?>(null)
        : ref.watch(goodsOfInvoiceProvider(key));
    // while the list is read again, or could not be read, nobody knows what is out: the button waits
    final known = read is AsyncData<List<GoodsWithCustomer>?> && !read.isLoading;
    // a failed read is said below and keeps the button from being pressed
    final goods = read.value ?? const <GoodsWithCustomer>[]; // empty-ok: see above
    final answered = goods.every((g) => _answer(g) != null);
    return AlertDialog(
      title: Text(l10n.invoiceVoidAction),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.invoiceVoidConfirm(invoice.number)),
          if (read.hasError && !read.isLoading) ...[
            const FormGap(),
            ReadFailureBanner(
              key: const ValueKey('invoice-void-goods-failed'),
              error: read.error!,
              refusal: knownRefusalText(l10n, read.error!),
              retryKey: const ValueKey('invoice-void-goods-retry'),
              onRetry: () => ref.invalidate(goodsOfInvoiceProvider(key)),
            ),
          ] else if (!known) ...[
            const FormGap(),
            const LinearProgressIndicator(key: ValueKey('invoice-void-goods-reading')),
          ] else if (goods.isNotEmpty) ...[
            const FormGap(),
            Row(
              children: [
                Expanded(child: Text(l10n.invoiceVoidGoodsTitle, style: Theme.of(context).textTheme.titleSmall)),
                HelpDot(l10n.invoiceVoidGoodsTitle, anchor: MoneyHelpAnchor.moneyInvoiceGoodsCancelled),
              ],
            ),
            for (final g in goods) ..._question(g),
            const FormGap.small(),
            Text(
              answered ? l10n.invoiceVoidGoodsHint : l10n.invoiceVoidGoodsUnanswered,
              key: const ValueKey('invoice-void-goods-hint'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('invoice-actions-cancel-3'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('invoice-void-confirm'),
          onPressed: known && answered ? () => _confirm(goods) : null,
          child: Text(l10n.invoiceVoidAction),
        ),
      ],
    );
  }

  /// The line [g] with its two answers.
  List<Widget> _question(GoodsWithCustomer g) => [
    const FormGap.small(),
    Text('${g.name} · ${goodsAmount(context, g)}'),
    AppChoiceChips<GoodsWhere>(
      selected: _answer(g),
      // recorder-key-exempt: each answer below carries its key
      onSelected: (where) => setState(() => _chosen[g.lineId] = where),
      choices: [
        for (final (where, label) in [
          (GoodsWhere.back, context.l10n.invoiceVoidGoodsBack),
          (GoodsWhere.out, context.l10n.invoiceVoidGoodsOut),
        ])
          AppChoice(value: where, label: label, key: ValueKey('invoice-void-goods-${g.lineId}-${where.wire}')),
      ],
    ),
  ];

  /// Closes with exactly the answers that are seen for [goods]; where nothing was asked, with none.
  void _confirm(List<GoodsWithCustomer> goods) => Navigator.of(context).pop<InvoiceVoidChoice>((
    goods: goods.isEmpty ? null : {for (final g in goods) g.lineId: _answer(g)!},
  ));
}

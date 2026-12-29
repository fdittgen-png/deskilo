// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before an invoice or a credit note is marked erroneous. When goods of an invoice are with the customer, each
// line is asked whether they are back; when goods a credit note brought in lie here, each line is asked whether they stay.
// The button waits for every answer; without goods it is the plain question.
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
import '../goods_with_customer_section.dart' show amountOfGoods, goodsAmount;
import 'credit_goods_hints.dart';

/// What the person confirmed: the answers for the goods of an invoice, or for those of a credit note; null where nothing was
/// asked.
typedef InvoiceVoidChoice = ({GoodsAnswers? goods, CreditGoodsAnswers? creditGoods});

/// Asks whether [invoice], an invoice or a credit note, is marked erroneous; closes with an [InvoiceVoidChoice], or with null
/// when it is not.
class InvoiceVoidDialog extends ConsumerStatefulWidget {
  const InvoiceVoidDialog({super.key, required this.invoice});

  final Invoice invoice;

  @override
  ConsumerState<InvoiceVoidDialog> createState() => _InvoiceVoidDialogState();
}

class _InvoiceVoidDialogState extends ConsumerState<InvoiceVoidDialog> {
  /// What the person chose for the goods of an invoice, by line; a line they did not touch has what is chosen beforehand.
  final GoodsAnswers _chosen = {};

  /// What the person chose for the goods of a credit note, by line; nothing is chosen beforehand.
  final CreditGoodsAnswers _credited = {};

  /// The answer of [line] as it stands; null while there is none.
  GoodsWhere? _answer(GoodsWithCustomer line) => _chosen[line.lineId] ?? line.presumed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final invoice = widget.invoice;
    final key = (workspaceId: invoice.workspaceId, invoiceId: invoice.id);
    // a document without lines of goods asks nothing and reads nothing
    final sold = goodsLinesOf(invoice.lines).isNotEmpty;
    // the server asks as of a credit note exactly where a document credits another one, not wherever the total is negative
    if (invoice.creditOfInvoiceId != null) {
      return _dialog<GoodsOfCreditNote>(
        read: sold ? ref.watch(goodsOfCreditNoteProvider(key)) : const AsyncData(null),
        onRetry: () => ref.invalidate(goodsOfCreditNoteProvider(key)),
        answered: (g) => _credited[g.lineId] != null,
        question: _creditQuestion,
        hints: (goods) => creditGoodsHints(l10n, goods, _credited),
        choice: (goods) => (goods: null, creditGoods: {for (final g in goods) g.lineId: _credited[g.lineId]!}),
      );
    }
    return _dialog<GoodsWithCustomer>(
      read: sold ? ref.watch(goodsOfInvoiceProvider(key)) : const AsyncData(null),
      onRetry: () => ref.invalidate(goodsOfInvoiceProvider(key)),
      answered: (g) => _answer(g) != null,
      question: _question,
      hints: (goods) => [if (goods.every((g) => _answer(g) != null)) l10n.invoiceVoidGoodsHint],
      choice: (goods) => (goods: {for (final g in goods) g.lineId: _answer(g)!}, creditGoods: null),
    );
  }

  /// The question for either kind of document: [read] lists its goods, [question] asks about one line, [answered] says
  /// whether that line has its answer, [hints] what follows from the lines and the answers, [choice] what is given back.
  Widget _dialog<G>({
    required AsyncValue<List<G>?> read,
    required VoidCallback onRetry,
    required bool Function(G line) answered,
    required List<Widget> Function(G line) question,
    required List<String> Function(List<G> goods) hints,
    required InvoiceVoidChoice Function(List<G> goods) choice,
  }) {
    final l10n = context.l10n;
    // while the list is read again, or could not be read, nobody knows where the goods are: the button waits
    final known = read is AsyncData<List<G>?> && !read.isLoading;
    // a failed read is said below and keeps the button from being pressed
    final goods = read.value ?? <G>[]; // empty-ok: see above
    final complete = goods.every(answered);
    return AlertDialog(
      title: Text(l10n.invoiceVoidAction),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.invoice.creditOfInvoiceId == null
                ? l10n.invoiceVoidConfirm(widget.invoice.number)
                : l10n.creditVoidConfirm(widget.invoice.number),
          ),
          if (read.hasError && !read.isLoading) ...[
            const FormGap(),
            ReadFailureBanner(
              key: const ValueKey('invoice-void-goods-failed'),
              error: read.error!,
              refusal: knownRefusalText(l10n, read.error!),
              retryKey: const ValueKey('invoice-void-goods-retry'),
              onRetry: onRetry,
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
            for (final g in goods) ...[const FormGap.small(), ...question(g)],
            const FormGap.small(),
            Text(
              [if (!complete) l10n.invoiceVoidGoodsUnanswered, ...hints(goods)].join('\n'),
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
          // exactly the answers that are seen are given back; where nothing was asked, none
          onPressed: known && complete
              ? () => Navigator.of(context).pop<InvoiceVoidChoice>(
                  goods.isEmpty ? (goods: null, creditGoods: null) : choice(goods),
                )
              : null,
          child: Text(l10n.invoiceVoidAction),
        ),
      ],
    );
  }

  /// The line [g] of an invoice with its two answers.
  List<Widget> _question(GoodsWithCustomer g) => [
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

  /// The line [g] of a credit note, the place its goods lie at, what is to know of it, and its two answers.
  List<Widget> _creditQuestion(GoodsOfCreditNote g) => [
    Text('${g.name} · ${amountOfGoods(context, g.quantity, g.unit)}'),
    if (g.place.isNotEmpty)
      Text(
        context.l10n.creditVoidGoodsPlace(g.place),
        key: ValueKey('invoice-void-goods-${g.lineId}-place'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    if (creditGoodsLineHint(context.l10n, g) case final hint?)
      Text(hint, key: ValueKey('invoice-void-goods-${g.lineId}-note'), style: Theme.of(context).textTheme.bodySmall),
    AppChoiceChips<CreditGoodsWhere>(
      selected: _credited[g.lineId],
      // recorder-key-exempt: each answer below carries its key
      onSelected: (where) => setState(() => _credited[g.lineId] = where),
      choices: [
        for (final (where, label) in [
          (CreditGoodsWhere.here, context.l10n.creditVoidGoodsHere),
          (CreditGoodsWhere.gone, context.l10n.creditVoidGoodsGone),
        ])
          AppChoice(value: where, label: label, key: ValueKey('invoice-void-goods-${g.lineId}-${where.wire}')),
      ],
    ),
  ];
}

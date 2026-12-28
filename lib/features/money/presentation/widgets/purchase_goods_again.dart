// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods of a purchase order that were refused: whether the supplier sends others for them. Asked while the delivery is recorded, and
// changed later on the page of the order; on an order shared with a linked supplier that one says it.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/order_rest_refusal.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart' show FormErrorsScope;
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_goods_again.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../../providers/counterpart_providers.dart';
import '../orders/close_rest_sheet.dart' show restRefusalWords;
import 'purchase_labels.dart';

/// The words for a refusal of what a buyer said of refused goods of [supplier]; null when the general words fit.
String? _refusalText(AppLocalizations l10n, Object error, String supplier) =>
    switch (PurchaseGoodsAgainRefusal.of(error)) {
      PurchaseGoodsAgainRefusal.linked => l10n.purchaseGoodsAgainLinked(supplier),
      PurchaseGoodsAgainRefusal.cameAgain => l10n.purchaseGoodsAgainCame,
      null => restRefusalWords(l10n, orderRestRefusalWord(error)),
    };

/// "3 pieces come again" of [line]; nothing where none do.
class PurchaseLineComesAgain extends StatelessWidget {
  const PurchaseLineComesAgain({required this.line, super.key});

  final PurchaseOrderLine line;

  @override
  Widget build(BuildContext context) => line.stillComesAgain > ExactQuantity.zero
      ? Text(
          context.l10n.purchaseGoodsAgainCount(
            purchaseQuantityInUnit(context.l10n, appFormatOf(context), line.stillComesAgain, line.unit),
          ),
          key: ValueKey('purchase-order-again-${line.lineNo}'),
          style: Theme.of(context).textTheme.bodySmall,
        )
      : const SizedBox.shrink();
}

/// Below a refused quantity of the line [lineNo] of a delivery: who says whether the goods are sent again, or the question.
class PurchaseGoodsAgainQuestion extends StatelessWidget {
  const PurchaseGoodsAgainQuestion({
    required this.lineNo,
    required this.supplier,
    required this.linked,
    required this.answer,
    required this.onAnswer,
    super.key,
  });

  final int lineNo;
  final String supplier;

  /// Whether the supplier shares the order: then nothing is asked.
  final bool linked;

  /// What was answered; null until something was, for nothing is chosen in advance.
  final bool? answer;
  final ValueChanged<bool?> onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (linked) return Text(l10n.purchaseGoodsAgainLinked(supplier), key: ValueKey('purchase-order-receive-again-linked-$lineNo'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HelpDotTitle(
          l10n.purchaseGoodsAgainQuestion,
          l10n.purchaseGoodsAgainQuestion,
          anchor: MoneyHelpAnchor.moneyPurchasesDelivery,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        AppRadioRows<bool?>(
          key: ValueKey('purchase-order-receive-again-$lineNo'),
          selected: answer,
          onSelected: (chosen) {
            FormErrorsScope.maybeOf(context)?.onEdit('again-$lineNo');
            onAnswer(chosen);
          },
          rows: [
            AppRadioRow(
              value: true,
              key: ValueKey('purchase-order-receive-again-yes-$lineNo'),
              title: Text(l10n.purchaseGoodsAgainYes),
              subtitle: Text(l10n.purchaseGoodsAgainYesHint),
            ),
            AppRadioRow(
              value: false,
              key: ValueKey('purchase-order-receive-again-no-$lineNo'),
              title: Text(l10n.stockReversalAgainNo),
              subtitle: Text(l10n.purchaseGoodsAgainNoHint),
            ),
          ],
        ),
        FieldProblem(fieldKey: 'again-$lineNo'),
      ],
    );
  }
}

/// On the page of an order that is not shared: what was said of its refused goods, changed line by line.
class PurchaseGoodsAgainActions extends ConsumerStatefulWidget {
  const PurchaseGoodsAgainActions({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  /// Whether goods of [order] were refused and it still takes others for them.
  static bool offered(PurchaseOrder order) =>
      (order.receivable || order.state == PurchaseOrderState.received) &&
      order.lines.any((l) => l.refusedForGood > ExactQuantity.zero || l.stillComesAgain > ExactQuantity.zero);

  @override
  ConsumerState<PurchaseGoodsAgainActions> createState() => _PurchaseGoodsAgainActionsState();
}

class _PurchaseGoodsAgainActionsState extends ConsumerState<PurchaseGoodsAgainActions> {
  /// What the server refused last, in words.
  String? _refusal;
  bool _busy = false;

  /// Asks whether the goods [quantity] of [line] are really not expected any more; true when the person says so.
  Future<bool> _sure(PurchaseOrderLine line, String quantity) async {
    final answer = await showAppDialog<bool>(
      context: context,
      builder: (_) => StopGoodsAgainDialog(quantity: quantity, item: line.description),
    );
    return answer ?? false;
  }

  /// Says that [quantity] of the refused goods of [line] comes again, and keeps the words of a refusal.
  Future<void> _say(PurchaseOrderLine line, ExactQuantity quantity) async {
    final l10n = context.l10n;
    final requestId = newRequestId();
    setState(() => _busy = true);
    final problem = await guardSave(
      domain: 'money',
      message: 'purchase order goods again failed',
      requestId: requestId,
      action: () async {
        await ref.read(purchaseOrderCommandsProvider).goodsAgain(widget.workspaceId, widget.order, line, quantity, requestId);
      },
      problem: (e) => _refusalText(l10n, e, widget.order.supplierName) ?? l10n.purchaseOrderRefused,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refusal = problem;
    });
  }

  /// Closes the refused goods of [line] that still come again, once the person confirmed it. What already arrived in the place of
  /// others stays.
  Future<void> _stop(PurchaseOrderLine line, String quantity) async {
    if (await _sure(line, quantity) && mounted) await _say(line, line.replacedQuantity - line.stillComesAgain);
  }

  /// The two things that can be said of [line], each only while there are goods it is about.
  Widget _line(BuildContext context, PurchaseOrderLine line) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String words(ExactQuantity q) => purchaseQuantityInUnit(l10n, format, q, line.unit);
    final n = line.lineNo;
    return Column(
      key: ValueKey('purchase-order-again-line-$n'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.refusedForGood > ExactQuantity.zero) ...[
          Text(l10n.purchaseGoodsAgainClosedLine(words(line.refusedForGood), line.description)),
          TextButton(
            key: ValueKey('purchase-order-again-open-$n'),
            onPressed: _busy ? null : () => unawaited(_say(line, line.rejectedQuantity)),
            child: Text(l10n.purchaseGoodsAgainOpen),
          ),
        ],
        if (line.stillComesAgain > ExactQuantity.zero) ...[
          Text(l10n.purchaseGoodsAgainOpenLine(words(line.stillComesAgain), line.description)),
          TextButton(
            key: ValueKey('purchase-order-again-stop-$n'),
            onPressed: _busy ? null : () => unawaited(_stop(line, words(line.stillComesAgain))),
            child: Text(l10n.purchaseGoodsAgainStop),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final shared = ref.watch(counterpartsProvider(widget.workspaceId));
    // until it is known who says it nothing is offered; where it cannot be read the server refuses in words
    if (shared.isLoading && !shared.hasValue) return const SizedBox.shrink();
    if (supplierSaysGoodsAgain(shared.settled, widget.order.id)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('purchase-order-goods-again'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        for (final l in widget.order.lines) _line(context, l),
        if (_refusal case final words?)
          Text(
            words,
            key: const ValueKey('purchase-order-again-refused'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
      ],
    );
  }
}

/// Asks whether [quantity] of [item] does not come any more; answers true or false.
@visibleForTesting
class StopGoodsAgainDialog extends StatelessWidget {
  const StopGoodsAgainDialog({required this.quantity, required this.item, super.key});

  /// How much is closed, formatted with its unit.
  final String quantity;
  final String item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.purchaseGoodsAgainStopTitle),
      content: Text(l10n.purchaseGoodsAgainStopText(quantity, item)),
      actions: [
        TextButton(
          key: const ValueKey('purchase-order-again-stop-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('purchase-order-again-stop-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.purchaseGoodsAgainStopConfirm),
        ),
      ],
    );
  }
}

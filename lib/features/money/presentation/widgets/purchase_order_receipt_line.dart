// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of a delivery being recorded: the item with what was ordered, how much arrived, how much of it was rejected
// and what is accepted. Beside a wide window it is a row, on a phone a card with the two fields side by side.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import 'purchase_goods_again.dart';
import 'purchase_labels.dart';

/// The window width from which a line stands as one row.
// content-fit: the item's words and its two quantity fields side by side
const double _rowFrom = 768;

/// The width of a quantity field in a row.
const double _fieldWidth = 104;

/// The row or card of [line] in the form that records a delivery.
class PurchaseOrderReceiptLine extends StatelessWidget {
  const PurchaseOrderReceiptLine({
    required this.line,
    required this.fields,
    required this.accepted,
    required this.rejects,
    required this.again,
    super.key,
  });

  final PurchaseOrderLine line;

  /// The fields of the form; this line's are `line-N`, `rejected-N` and `reason-N`.
  final FormControllers fields;

  /// What the two quantities come to; below zero while they do not add up.
  final ExactQuantity Function() accepted;

  /// Whether the line rejects anything, so its reason is asked.
  final bool Function() rejects;

  /// Whether the supplier sends others for what is rejected: asked, or who says it.
  final Widget again;

  @override
  Widget build(BuildContext context) {
    final n = line.lineNo;
    // the accepted quantity and the reason follow what is typed, without building the whole form again
    return ListenableBuilder(
      listenable: Listenable.merge([fields['line-$n'], fields['rejected-$n']]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= _rowFrom; // content-fit: the item beside its two fields
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Row(
                key: ValueKey('purchase-order-receive-row-$n'),
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.sm,
                children: [
                  Expanded(child: _words(context)),
                  SizedBox(width: _fieldWidth, child: _arrivedField(context)),
                  SizedBox(width: _fieldWidth, child: _rejectedField(context)),
                ],
              )
            else ...[
              _words(context),
              const FormGap.small(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.sm,
                children: [
                  Expanded(child: _arrivedField(context)),
                  Expanded(child: _rejectedField(context)),
                ],
              ),
            ],
            if (rejects()) ...[
              const FormGap.small(),
              AppTextField(
                key: ValueKey('purchase-order-receive-reason-$n'),
                controller: fields['reason-$n'],
                fieldKey: 'reason-$n',
                label: context.l10n.purchaseOrderReceiveRejectionReason,
                maxLength: TextLimits.goodsReceiptRejectionReason,
              ),
              const FormGap.small(),
              again,
            ],
          ],
        );
        return wide
            ? content
            : Card(
                key: ValueKey('purchase-order-receive-card-$n'),
                margin: EdgeInsets.zero,
                child: Padding(padding: AppSpacing.mdAll, child: content),
              );
      },
    );
  }

  /// The item, what was ordered and is to come, and what is accepted once something is rejected.
  Widget _words(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final theme = Theme.of(context).textTheme;
    final taken = accepted();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(line.description, style: theme.titleSmall),
        Text(
          l10n.purchaseOrderReceiveOrdered(
            purchaseQuantityInUnit(l10n, format, line.ordered, line.unit),
            purchaseQuantityInUnit(l10n, format, line.remaining, line.unit),
          ),
          key: ValueKey('purchase-order-receive-ordered-${line.lineNo}'),
          style: theme.bodySmall,
        ),
        PurchaseLineComesAgain(line: line),
        if (!taken.isNegative)
          Text(
            l10n.purchaseOrderReceiveAccepted(purchaseQuantityInUnit(l10n, format, taken, line.unit)),
            key: ValueKey('purchase-order-receive-accepted-${line.lineNo}'),
            style: theme.bodySmall,
          ),
      ],
    );
  }

  /// How much arrived, preset to what is left.
  Widget _arrivedField(BuildContext context) => _quantityField(
    name: 'line',
    label: context.l10n.purchaseOrderReceiveArrived,
  );

  /// How much of it was refused at the door.
  Widget _rejectedField(BuildContext context) => _quantityField(
    name: 'rejected',
    label: context.l10n.purchaseOrderReceiveRejected,
  );

  /// The quantity field [name] of this line.
  Widget _quantityField({required String name, required String label}) => AppTextField(
    key: ValueKey('purchase-order-receive-$name-${line.lineNo}'),
    controller: fields['$name-${line.lineNo}'],
    fieldKey: '$name-${line.lineNo}',
    label: label,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
  );
}

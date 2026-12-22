// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the order editor asks of each line beside what every document's line asks: the day it is wanted by, and, where
// goods leave on deliveries, whether a part of a goods line may be delivered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/customer_order_header.dart';
import '../screens/money_view_data.dart';
import '../standalone/line_wanted_field.dart';
import '../standalone/standalone_line_form.dart';
import 'partial_delivery_field.dart';

/// The order's own fields of the line [line], which stands at [index] in the form.
class OrderLineFields extends ConsumerWidget {
  const OrderLineFields({
    super.key,
    required this.index,
    required this.line,
    required this.workspaceId,
    required this.order,
    required this.locked,
    required this.onChanged,
  });

  final int index;
  final StandaloneLineForm line;
  final String workspaceId;

  /// What the line takes from its order as the form stands: its customer, the day the whole order is wanted by and its
  /// header.
  final ({String? subjectId, DateTime? wantedOn, CustomerOrderHeader header}) order;

  /// While a save runs nothing changes.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // locked while the order's own day is set
      LineWantedField(
        key: ValueKey('order-line-$index-wanted-by'),
        line: line,
        fieldKey: 'order-line-$index-wanted-by-field',
        documentDay: order.wantedOn,
        lockedReason: context.l10n.orderLineDateSetByOrder,
        locked: locked,
        onChanged: onChanged,
      ),
      // only goods are delivered
      if (line.itemId != null && MoneyViewData.gates(ref).goodsDeliveryOn)
        // recorder-key-exempt: hands the callback on; the menu inside carries its key
        LinePartialDeliveryField(
          index: index,
          workspaceId: workspaceId,
          subjectId: order.subjectId,
          order: order.header.policies.partialDelivery,
          own: line.policies.partialDelivery,
          onChanged: locked
              ? null
              : (allowed) {
                  line.policies = line.policies.withPartialDelivery(allowed: allowed);
                  onChanged();
                },
        ),
    ],
  );
}

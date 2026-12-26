// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the order editor asks of a line that sells an item, beside what every document's line asks: where its goods go
// and, where goods leave on deliveries, whether a part of them may be delivered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/customer_order_header.dart';
import '../screens/money_view_data.dart';
import '../standalone/standalone_line_form.dart';
import '../widgets/line_address_field.dart';
import 'partial_delivery_field.dart';

/// The order's own fields of the line [line], which sells an item and stands at [index] in the form.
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

  /// What the line takes from its order as the form stands: its customer and its header.
  final ({String? subjectId, CustomerOrderHeader header}) order;

  /// While a save runs nothing changes.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LineAddressField(
        key: ValueKey('order-line-$index-address-field'),
        index: index,
        line: line,
        workspaceId: workspaceId,
        document: (subjectId: order.subjectId, handover: order.header.handover),
        locked: locked,
        onChanged: onChanged,
      ),
      // only goods are delivered
      for (final policy in MoneyViewData.gates(ref).salesPolicies)
        LinePolicyField(
          key: ValueKey('order-line-$index-${policy.slug}-field'),
          policy: policy,
          index: index,
          workspaceId: workspaceId,
          subjectId: order.subjectId,
          order: order.header.policies.said(policy),
          own: line.policies.said(policy),
          onChanged: locked
              ? null
              : (allowed) {
                  line.policies = line.policies.withPolicy(policy, allowed: allowed);
                  onChanged();
                },
        ),
    ],
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check", in a form whose delivery may be saved although no answer came: the order is read again and what the server
// holds of it stands in the form. The form stays open with its request id, so sending it once more never records the
// delivery twice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import 'purchase_labels.dart';

/// The button that reads the order again, and what was found: what arrived of each line, and what [more] adds.
class DeliveryOutcomeCheck extends ConsumerStatefulWidget {
  const DeliveryOutcomeCheck({
    required this.keyName,
    required this.workspaceId,
    required this.order,
    this.readAgain,
    this.more,
    super.key,
  });

  /// The key of the button, and what the keys of the lines found start with.
  final String keyName;
  final String workspaceId;

  /// The order as the form was opened on.
  final PurchaseOrder order;

  /// What is read again beside the order and its deliveries.
  final VoidCallback? readAgain;

  /// What stands under the lines of the order as it was read again.
  final Widget Function(PurchaseOrder order)? more;

  @override
  ConsumerState<DeliveryOutcomeCheck> createState() => _DeliveryOutcomeCheckState();
}

class _DeliveryOutcomeCheckState extends ConsumerState<DeliveryOutcomeCheck> {
  /// Whether the person asked: before that nothing here claims to be current.
  bool _asked = false;

  /// Reads the order, its deliveries and what the caller adds again.
  void _check() {
    ref
      ..invalidate(purchaseOrdersProvider(widget.workspaceId))
      ..invalidate(purchaseOrderReceiptsProvider(widget.workspaceId));
    widget.readAgain?.call();
    setState(() => _asked = true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OutlinedButton.icon(
        key: ValueKey(widget.keyName),
        onPressed: _check,
        icon: const Icon(Icons.fact_check_outlined),
        label: Text(context.l10n.stockPutAwayCheck),
      ),
      if (_asked) ..._found(context),
    ],
  );

  /// What was found, or that the order could not be read.
  List<Widget> _found(BuildContext context) {
    final orders = ref.watch(purchaseOrdersProvider(widget.workspaceId));
    if (orders.error case final error?) {
      return [
        KeyedSubtree(
          key: ValueKey('${widget.keyName}-order-failed'),
          child: ReadFailureBanner(error: error, onRetry: _check, retryKey: ValueKey('${widget.keyName}-order-retry')),
        ),
      ];
    }
    final order = orders.value?.where((o) => o.id == widget.order.id).firstOrNull;
    if (orders.isLoading || order == null) return const [LinearProgressIndicator()];
    return [
      for (final l in order.lines)
        Text(
          purchaseOrderReceivedText(context.l10n, appFormatOf(context), l),
          key: ValueKey('${widget.keyName}-received-${l.lineNo}'),
        ),
      ?widget.more?.call(order),
    ];
  }
}

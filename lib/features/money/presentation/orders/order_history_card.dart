// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The history card of an order's page: who moved the order and when, newest
// first and a page at a time, as the server reads it from the order's own rows.
// A history that could not be read says so with a way to ask again: it is never
// shown as an order nothing happened to, and an earlier page that could not be
// read leaves the events above it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import 'order_text.dart';

/// The events of the order [orderId] of [workspaceId], each with when it
/// happened and the person who acted when the server names one. The order's
/// page shows it under the order's revisions.
class OrderHistoryCard extends ConsumerWidget {
  const OrderHistoryCard({super.key, required this.workspaceId, required this.orderId, this.invoiceId, this.onDelivery});

  /// Leads to the delivery of the id, for the events of a delivery; null where the page shows no deliveries.
  final void Function(String deliveryId)? onDelivery;

  /// The invoice the order became, which its event opens; null while it has none.
  final String? invoiceId;

  final String workspaceId;
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, orderId: orderId);
    final read = ref.watch(customerOrderHistoryProvider(key));
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final format = appFormatOf(context);
    return KitCard(
      key: const ValueKey('order-history'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.orderHistoryTitle),
          switch (read) {
            AsyncError(:final error) => ReadFailureBanner(
              error: error,
              refusal: error is OrderRefusal ? orderRefusalText(l10n, error) : null,
              retryKey: const ValueKey('order-history-retry'),
              onRetry: () => ref.invalidate(customerOrderHistoryProvider(key)),
            ),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                for (final (i, event) in value.events.indexed)
                  Column(
                    key: ValueKey('order-event-$i'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (event.deliveryId case final delivery? when onDelivery != null)
                        TextButton(
                          key: ValueKey('order-event-delivery-$i'),
                          onPressed: () => onDelivery!(delivery),
                          child: Text(orderEventText(l10n, event)),
                        )
                      else if (event.kind == OrderEventKind.invoiced && invoiceId != null)
                        TextButton(
                          key: const ValueKey('order-event-invoice'),
                          onPressed: () => context.go(Routes.invoice(invoiceId!)),
                          child: Text(orderEventText(l10n, event)),
                        )
                      else
                        Text(orderEventText(l10n, event)),
                      Text(
                        switch (event.actor) {
                          final who? when who.isNotEmpty => l10n.orderEventWhenWho(format.dateTime(event.at), who),
                          _ => format.dateTime(event.at),
                        },
                        style: quiet,
                      ),
                    ],
                  ),
                ?_earlier(context, value, ref.read(customerOrderHistoryProvider(key).notifier).showEarlier),
              ],
            ),
            _ => const LinearProgressIndicator(),
          },
        ],
      ),
    );
  }

  /// What stands under the events of [shown]: the way to the earlier ones, their reading, or why they were not read with
  /// a way to ask [showEarlier] again; null when nothing is earlier.
  Widget? _earlier(BuildContext context, OrderHistoryShown shown, VoidCallback showEarlier) {
    final l10n = context.l10n;
    if (shown.loading) return const LinearProgressIndicator();
    if (shown.error case final error?) {
      return ReadFailureBanner(
        error: error,
        refusal: error is OrderRefusal ? orderRefusalText(l10n, error) : null,
        retryKey: const ValueKey('order-history-earlier-retry'),
        onRetry: showEarlier,
      );
    }
    if (shown.next == null) return null;
    return TextButton(
      key: const ValueKey('order-history-earlier'),
      onPressed: showEarlier,
      child: Text(l10n.orderHistoryEarlier),
    );
  }
}

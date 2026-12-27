// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Close the rest" of a sales order: the order's total now and after closing, read from the server before the person confirms.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import 'close_rest_sheet.dart';
import 'order_text.dart';

/// The order whose rest is closed.
typedef _Order = ({String workspaceId, String orderId});

/// Asks why the rest of an order is closed and closes it at the total shown; a refusal is told in the form. When goods left in
/// the meantime, the form says so, reads the total again and keeps what was typed. [reader] says who else reads the reason.
Future<void> showCloseSalesRestSheet(
  BuildContext context, {
  required String workspaceId,
  required String orderId,
  Widget? reader,
}) {
  final key = (workspaceId: workspaceId, orderId: orderId);
  // once it is closed there is no rest to ask about, while the form still waits for the page behind it
  var closed = false;
  return showCloseRestSheet(
    context,
    hint: context.l10n.orderRestHintSales,
    reader: reader,
    maxLength: TextLimits.salesOrderCancelReason,
    facts: (ref) => closed ? (ready: false, shown: const SizedBox.shrink()) : _totals(ref, key),
    close: (ref, reason, requestId) async {
      final l10n = ref.context.l10n;
      final format = appFormatOf(ref.context);
      final saves = SavedTables(ref, const ['customer_orders']);
      final read = ref.read(orderRestPreviewProvider(key));
      final shown = read.isCurrent ? read.value : null;
      // the button waits for the total, so there is one unless it began to be read again as the button was pressed
      if (shown == null) return l10n.orderRestTotalChanged;
      final outcome = await ref
          .read(customerOrderCommandProvider)
          .closeRest(
            workspaceId,
            orderId,
            revision: shown.revision,
            reason: reason,
            requestId: requestId,
            totalMinor: shown.totalAfter,
          );
      closed = outcome is CommandDone;
      // the form closes over an order that already says so; a refusal may mean that the order changed
      await saves.readAgain();
      return switch (outcome) {
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) =>
          refusal.kind == OrderRefusalKind.stale
              ? l10n.orderRestTotalChanged
              : orderRefusalText(l10n, refusal, format: format),
        CommandRefused(:final refusal) =>
          knownRefusalText(l10n, refusal.cause ?? refusal) ?? causeUnknown(l10n, l10n.failureNothingSaved),
        CommandHeld() => l10n.validationSentForApproval,
        CommandUnreached() => l10n.orderUnreached,
      };
    },
  );
}

/// The two totals of the order [key]; while they are read a progress, and what went wrong with a way to try again.
({bool ready, Widget shown}) _totals(WidgetRef ref, _Order key) {
  final l10n = ref.context.l10n;
  final format = appFormatOf(ref.context);
  final read = ref.watch(orderRestPreviewProvider(key));
  if (read.isCurrent) {
    final rest = read.requireValue;
    String amount(int minor) => format.money(minor, currency: rest.currency);
    return (
      ready: true,
      shown: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.orderRestTotalNow(amount(rest.totalBefore)), key: const ValueKey('close-rest-total-now')),
          Text(l10n.orderRestTotalAfter(amount(rest.totalAfter)), key: const ValueKey('close-rest-total-after')),
        ],
      ),
    );
  }
  final error = read.isLoading ? null : read.error;
  return (
    ready: false,
    shown: error == null
        ? const LinearProgressIndicator(key: ValueKey('close-rest-total-reading'))
        : ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('close-rest-total-retry'),
            refusal: error is OrderRefusal ? orderRefusalText(l10n, error, format: format) : null,
            // the order too: a newer revision may be what the refusal is about
            onRetry: () => ref
              ..invalidate(customerOrderProvider(key))
              ..invalidate(orderRestPreviewProvider(key)),
          ),
  );
}

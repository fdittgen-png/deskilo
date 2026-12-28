// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Confirmed payments on orders that have no document: neither the order's invoice nor a deposit invoice. VAT may be owed on
// them, and the return is made from documents, so its figures do not hold them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'order_deposit.dart';

/// A period of one business, from its first to its last day.
typedef OrderPaymentsPeriod = ({String workspaceId, DateTime from, DateTime to});

/// One payment on an order without a document.
@immutable
class OrderPaymentLeftOut {
  const OrderPaymentLeftOut({
    required this.orderId,
    required this.orderReference,
    required this.paymentId,
    required this.customer,
    required this.day,
    required this.amountMinor,
    required this.currency,
    required this.reason,
    this.missing = const [],
    this.earlier = false,
  });

  /// Reads one row of `order_payments_left_out_v1`.
  factory OrderPaymentLeftOut.fromJson(JsonReader r) => OrderPaymentLeftOut(
    orderId: r.string('order_id'),
    orderReference: r.stringOr('order_reference'),
    paymentId: r.string('payment_id'),
    customer: r.stringOr('customer'),
    day: r.dateTime('day'),
    amountMinor: r.integer('amount_cents'),
    currency: r.string('currency'),
    reason: NoDepositReason.maybeFromWire(r.stringOrNull('reason')) ?? NoDepositReason.unknown,
    missing: r.strings('missing'),
    earlier: r.isTrue('earlier'),
  );

  final String orderId;
  final String orderReference;
  final String paymentId;

  /// The customer's name on a document.
  final String customer;

  /// The day the money came in.
  final DateTime day;

  /// What of the payment no invoice used, in the smallest unit of [currency].
  final int amountMinor;
  final String currency;
  final NoDepositReason reason;

  /// What the issuer missed for the deposit invoice, by its own keys.
  final List<String> missing;

  /// Whether the money came in before the period that was asked for.
  final bool earlier;

  /// Whether the server can make the deposit invoice now: none was tried yet, or what was missing may be there by now.
  bool get canBeMade => reason == NoDepositReason.notMade || reason == NoDepositReason.missing;
}

/// Lists the payments on orders without a document.
abstract interface class OrderPaymentsLeftOutReader {
  /// Those of [period], and those of before it that still have no document; the oldest first.
  Future<List<OrderPaymentLeftOut>> read(OrderPaymentsPeriod period);
}

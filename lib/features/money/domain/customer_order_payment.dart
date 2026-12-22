// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an order was paid, as the server reads it from the order's invoice:
// the order keeps no payment of its own, so this follows the invoice. Nothing
// here computes an amount.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// Where the payment of an order stands, by the server's word.
enum OrderPaymentState {
  /// The order has no invoice yet: nothing can have been paid on it.
  none('none'),

  /// Invoiced, and nothing of the invoice paid.
  unpaid('unpaid'),

  /// Invoiced, and part of the invoice paid.
  partly('partly'),

  /// Invoiced, and nothing of the invoice left open.
  paid('paid'),

  /// The invoice was cancelled: it counts for nothing, so nothing is paid and nothing is owed.
  voided('void'),

  /// Credit notes that stand reach the invoice's total: nothing is owed on it.
  credited('credited');

  const OrderPaymentState(this.wire);

  /// The server's word.
  final String wire;

  /// The state the server named by [wire]; a word this app does not know (a newer server's) reads as none, so the
  /// order is never shown as paid by a guess.
  static OrderPaymentState of(String? wire) => values.firstWhere((s) => s.wire == wire, orElse: () => none);
}

/// The payment of an order's invoice, as the order's reader answers it: the
/// state, the invoice it is of, and what was paid and what is open, in the
/// invoice's minor units.
@immutable
class OrderPayment {
  const OrderPayment({required this.state, this.invoiceId, this.paidMinor = 0, this.openMinor = 0});

  /// Reads the `payment` of an order; none (a server before the payment state) is [OrderPayment.none].
  factory OrderPayment.fromJson(JsonReader? r) {
    if (r == null) return none;
    return OrderPayment(
      state: OrderPaymentState.of(r.stringOrNull('state')),
      invoiceId: r.stringOrNull('invoice_id'),
      paidMinor: r.intOrNull('paid_minor') ?? 0,
      openMinor: r.intOrNull('open_minor') ?? 0,
    );
  }

  /// No invoice, nothing paid.
  static const none = OrderPayment(state: OrderPaymentState.none);

  final OrderPaymentState state;

  /// The order's invoice; null while it has none.
  final String? invoiceId;

  /// What was paid of what the invoice still asks, its credit notes taken off, in its minor units.
  final int paidMinor;

  /// What is still open on the invoice, in its minor units.
  final int openMinor;
}

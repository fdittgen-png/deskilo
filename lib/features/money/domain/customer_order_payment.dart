// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an order was paid, as the server reads it from the order's invoice:
// the order keeps no payment of its own, so this follows the invoice. Nothing
// here computes an amount.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'order_collective.dart';
import 'order_deposit.dart';

import 'payment_method.dart';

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
  credited('credited'),

  /// Part of the invoice was paid and the rest given up: nothing is asked for any more, and it was not paid in full.
  givenUp('given_up');

  const OrderPaymentState(this.wire);

  /// The server's word.
  final String wire;

  /// The state the server named by [wire]; a word this app does not know (a newer server's) reads as none, so the
  /// order is never shown as paid by a guess.
  static OrderPaymentState of(String? wire) => values.firstWhere((s) => s.wire == wire, orElse: () => none);
}

/// One payment recorded from an order before its invoice, confirmed and not used up: a credit on the customer's account.
@immutable
class OrderAdvance {
  const OrderAdvance({required this.paymentId, required this.leftMinor});

  /// Reads one entry of the payment's `advances`.
  factory OrderAdvance.fromJson(JsonReader r) =>
      OrderAdvance(paymentId: r.string('payment_id'), leftMinor: r.integer('left_minor'));

  /// The credit on the customer's account, which the assignment to an invoice names.
  final String paymentId;

  /// What no invoice has taken of it yet, in the business's minor units.
  final int leftMinor;
}

/// What an issuer records from an order as received before its invoice.
@immutable
class OrderPaymentInput {
  const OrderPaymentInput({
    required this.amountMinor,
    required this.method,
    required this.paidOn,
    this.note = '',
    this.depositVatMinor,
  });

  final int amountMinor;
  final PaymentMethod method;

  /// The day the money came in.
  final DateTime paidOn;
  final String note;

  /// The VAT of the deposit invoice as it was shown; the server refuses when it changed. Null when none was shown.
  final int? depositVatMinor;
}

/// Records money received before an order is invoiced.
abstract interface class OrderPaymentRecorder {
  /// Records [input] for the confirmed order [orderId]; the same [requestId] records it once. Answers the payment, which
  /// waits for its confirmation as every payment does.
  Future<String> recordPayment(
    String workspaceId,
    String orderId, {
    required OrderPaymentInput input,
    required String requestId,
  });
}

/// The payment of an order's invoice, as the order's reader answers it: the
/// state, the invoice it is of, what was paid and what is open, in the
/// invoice's minor units, and what was received in advance: confirmed and not used, or
/// awaiting its confirmation.
@immutable
class OrderPayment {
  const OrderPayment({
    required this.state,
    this.invoiceId,
    this.paidMinor = 0,
    this.openMinor = 0,
    this.givenUpMinor = 0,
    this.advanceMinor = 0,
    this.advancePendingMinor = 0,
    this.advances = const [],
    this.deposits,
    this.collective,
  });

  /// Reads the `payment` of an order; none (a server before the payment state) is [OrderPayment.none].
  factory OrderPayment.fromJson(JsonReader? r) {
    if (r == null) return none;
    return OrderPayment(
      state: OrderPaymentState.of(r.stringOrNull('state')),
      invoiceId: r.stringOrNull('invoice_id'),
      paidMinor: r.intOrNull('paid_minor') ?? 0,
      openMinor: r.intOrNull('open_minor') ?? 0,
      // a server before the one balance does not say it
      givenUpMinor: r.intOrNull('given_up_minor') ?? 0,
      // a server before the advances sends none of the three
      advanceMinor: r.intOrNull('advance_minor') ?? 0,
      advancePendingMinor: r.intOrNull('advance_pending_minor') ?? 0,
      advances: [for (final a in r.list('advances')) OrderAdvance.fromJson(JsonReader.of(a, context: 'advances'))],
      deposits: OrderDeposits.maybeFromJson(r),
      collective: OrderCollective.maybeFromJson(r.objectOrNull('collective')),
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

  /// What of the invoice was given up, in its minor units: neither paid nor open.
  final int givenUpMinor;

  /// What the order's confirmed advances still hold together, in minor units: a credit of the customer.
  final int advanceMinor;

  /// What was recorded in advance and still awaits its confirmation, in minor units: not yet a credit of the customer.
  final int advancePendingMinor;

  /// Those advances, the one recorded first first.
  final List<OrderAdvance> advances;

  /// The deposit invoices of the order; null from a server that does not know them.
  final OrderDeposits? deposits;

  /// The collective invoice the order's invoice was taken into, whose state [state] is; null while it stands alone.
  final OrderCollective? collective;

  /// Whether [paidMinor], [openMinor] and [givenUpMinor] say what became of this order's own amount.
  bool get amountsKnown => collective?.divided ?? true;

  /// What was paid or asked in advance, each amount once: the deposits that stand and the payments without one.
  int get prepaidMinor => (deposits?.totalMinor ?? 0) + advanceMinor + advancePendingMinor;
}

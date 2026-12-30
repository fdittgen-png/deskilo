// SPDX-License-Identifier: AGPL-3.0-or-later
// The deposit invoices of an order as its reader names them, and what a payment on it would make, asked before it is
// recorded.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'order_collective.dart';

/// One deposit invoice that stands on an order.
@immutable
class OrderDeposit {
  const OrderDeposit({
    required this.invoiceId,
    required this.number,
    required this.amountMinor,
    this.vatMinor = 0,
    this.dueMinor = 0,
    this.givenUpMinor = 0,
    this.fromPayment = false,
    this.askedOn,
    this.collective,
  });

  /// Reads one entry of the payment's `deposits`.
  factory OrderDeposit.fromJson(JsonReader r) => OrderDeposit(
    invoiceId: r.string('invoice_id'),
    number: r.stringOr('number'),
    amountMinor: r.integer('amount_minor'),
    vatMinor: r.intOrNull('vat_minor') ?? 0,
    dueMinor: r.intOrNull('due_minor') ?? 0,
    givenUpMinor: r.intOrNull('given_up_minor') ?? 0,
    fromPayment: r.isTrue('from_payment'),
    askedOn: r.dateTimeOrNull('asked_on'),
    collective: OrderCollective.maybeFromJson(r.objectOrNull('collective')),
  );

  final String invoiceId;
  final String number;
  final int amountMinor;

  /// The VAT within [amountMinor].
  final int vatMinor;

  /// What is still open on the invoice.
  final int dueMinor;

  /// What of the invoice was given up: nobody asks for it any more.
  final int givenUpMinor;

  /// Whether a payment made it; otherwise it was asked before the money.
  final bool fromPayment;
  final DateTime? askedOn;

  /// The collective invoice it was taken into, where its money is recorded; null while it stands alone.
  final OrderCollective? collective;

  /// Whether money is still owed on it: a payment then belongs to this invoice.
  bool get unpaid => dueMinor > 0;
}

/// A payment whose deposit invoice could not be made, and what was missing for it.
@immutable
class OrderDepositMissing {
  const OrderDepositMissing({required this.paymentId, required this.amountMinor, this.missing = const []});

  /// Reads one entry of the payment's `deposits_missing`.
  factory OrderDepositMissing.fromJson(JsonReader r) => OrderDepositMissing(
    paymentId: r.string('payment_id'),
    amountMinor: r.integer('amount_minor'),
    missing: r.strings('missing'),
  );

  final String paymentId;
  final int amountMinor;

  /// The facts the issuer named, by its own keys.
  final List<String> missing;
}

/// Why money that came in for an order has no document of its own.
enum NoDepositReason {
  /// The app knows no deposit invoice for the country of the business.
  country('country'),

  /// The business has standalone invoices switched off.
  switchedOff('switched_off'),

  /// The issuer missed something for it.
  missing('missing'),

  /// A part of the money went to another invoice, so none can be made over the whole payment.
  partUsed('part_used'),

  /// It can be made now: the money came in before the app made them, or while they were switched off.
  notMade('not_made'),

  /// A word of a newer server.
  unknown('');

  const NoDepositReason(this.wire);

  /// The server's word.
  final String wire;

  /// The reason the server names with [word]; null when it names none.
  static NoDepositReason? maybeFromWire(String? word) =>
      word == null ? null : values.firstWhere((r) => r.wire == word, orElse: () => unknown);
}

/// Every deposit of an order: those that stand, those that could not be made, and whether a payment makes one.
@immutable
class OrderDeposits {
  const OrderDeposits({this.standing = const [], this.missing = const [], this.applies = false, this.noneReason});

  /// Reads the deposits from the `payment` of an order; null from a server that does not know them.
  static OrderDeposits? maybeFromJson(JsonReader r) => r.raw('deposits') is! List
      ? null
      : OrderDeposits(
          standing: r.objects('deposits', OrderDeposit.fromJson),
          missing: r.objects('deposits_missing', OrderDepositMissing.fromJson),
          applies: r.isTrue('deposits_apply'),
          noneReason: NoDepositReason.maybeFromWire(r.stringOrNull('deposits_none_reason')),
        );

  final List<OrderDeposit> standing;
  final List<OrderDepositMissing> missing;

  /// Whether a payment that is confirmed now makes its deposit invoice.
  final bool applies;

  /// Why a payment makes none although VAT may be owed on it; null where it makes one, or no VAT is owed.
  final NoDepositReason? noneReason;

  /// What the deposits that stand come to together, paid or not.
  int get totalMinor => standing.fold(0, (sum, d) => sum + d.amountMinor);

  /// The deposit whose money is awaited; null when every one is paid.
  OrderDeposit? get unpaid => standing.where((d) => d.unpaid).firstOrNull;
}

/// What becomes of a payment's deposit invoice.
enum PaymentDepositState {
  /// It is made over exactly the amount paid.
  made('made'),

  /// Something is missing for it: the payment can be recorded, and the invoice made later.
  missing('missing'),

  /// None is made for this order.
  none('none');

  const PaymentDepositState(this.wire);

  /// The server's word.
  final String wire;
}

/// The server's answer on the deposit invoice of one amount.
@immutable
class PaymentDeposit {
  const PaymentDeposit(this.state, {this.vatMinor = 0, this.missing = const []});

  /// Reads the answer. A word this app does not know is no answer: nobody records money on a guess.
  factory PaymentDeposit.fromJson(JsonReader r) {
    final word = r.string('state');
    final state = PaymentDepositState.values.where((s) => s.wire == word).firstOrNull;
    if (state == null) throw FormatException('unknown state of a deposit invoice', word);
    return PaymentDeposit(state, vatMinor: r.intOrNull('vat_minor') ?? 0, missing: r.strings('missing'));
  }

  final PaymentDepositState state;
  final int vatMinor;
  final List<String> missing;
}

/// Asks what a payment on an order makes, and makes the deposit invoice a payment is still missing.
abstract interface class OrderDepositWork {
  /// What a payment of [amountMinor] on [orderId] that came in on [paidOn] would make; nothing is recorded. The deposit
  /// invoice states that day and takes its VAT rate.
  Future<PaymentDeposit> paymentDeposit(
    String workspaceId,
    String orderId, {
    required int amountMinor,
    required DateTime paidOn,
  });

  /// Makes the deposit invoice of the recorded payment [paymentId], once.
  Future<PaymentDeposit> makeDeposit(String workspaceId, String orderId, {required String paymentId});
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Bills paid with cash of a till: whether the money that left the drawer is
// recorded as the payment of its bill, what still waits for that, and why. Pure
// Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// Why the money that left the drawer is not recorded as the payment of its bill.
enum TillBillBlock {
  /// The person may not record outgoing payments.
  notAllowed('not_allowed'),

  /// The bill is not approved yet.
  notApproved('not_approved'),

  /// The bill is on hold.
  held('held'),

  /// The bill is not open any more.
  notOpen('not_open'),

  /// The bill is in another currency than the till.
  currency('currency'),

  /// Nothing is left to pay of the bill.
  paid('paid'),

  /// Another person must record it.
  otherPerson('other_person'),

  /// The money left the drawer in a closed period of the books.
  periodClosed('period_closed'),

  /// The payment somebody chose is not the money from the drawer: only the answer to that choice says it.
  notThisMoney('not_this_money'),

  /// The server refused, or said a reason this build does not know.
  refused('refused');

  const TillBillBlock(this.wire);

  /// The name on the wire.
  final String wire;

  /// The reason the server names [wire]; null when it names none.
  static TillBillBlock? fromWire(String? wire) =>
      wire == null ? null : values.where((b) => b.wire == wire).firstOrNull ?? refused;
}

/// What became of the bill a paid-out named: recorded as paid ([block] null), or why not.
@immutable
class TillBillAnswer {
  const TillBillAnswer.settled({required this.amountCents, required this.leftCents}) : block = null;

  const TillBillAnswer.waits(TillBillBlock this.block) : amountCents = 0, leftCents = 0;

  /// The answer of a command on a bill, and the `bill` of a cash entry.
  factory TillBillAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'till bill');
    if (!r.boolOr('settled', fallback: false)) {
      return TillBillAnswer.waits(TillBillBlock.fromWire(r.stringOrNull('reason')) ?? TillBillBlock.refused);
    }
    return TillBillAnswer.settled(amountCents: r.integer('amount_cents'), leftCents: r.intOrNull('left_cents') ?? 0);
  }

  /// What was recorded as paid.
  final int amountCents;

  /// What of the money that left the drawer no payment took: the bill owed less.
  final int leftCents;

  /// Why nothing was recorded; null when it was.
  final TillBillBlock? block;
}

/// A payment of the bill somebody recorded by hand, which may be this very money.
typedef TillBillPayment = ({String paymentId, DateTime paidOn, int amountCents});

/// Money that left a drawer for a bill and is not recorded as its payment yet.
@immutable
class TillBillWaiting {
  const TillBillWaiting({
    required this.entryId,
    required this.day,
    required this.leftCents,
    required this.currency,
    required this.purchaseId,
    required this.supplier,
    required this.reference,
    this.block,
    this.payments = const [],
  });

  /// One row of the server's list.
  factory TillBillWaiting.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bill paid from the drawer');
    return TillBillWaiting(
      entryId: r.string('entry_id'),
      day: _day(r, 'day'),
      leftCents: r.integer('left_cents'),
      currency: r.string('currency'),
      purchaseId: r.string('purchase_id'),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
      block: TillBillBlock.fromWire(r.stringOrNull('block')),
      payments: [for (final p in r.list('payments')) _payment(p)],
    );
  }

  /// The cash entry of the drawer.
  final String entryId;

  /// The day the money left the drawer.
  final DateTime day;

  /// What of it no payment of the bill took yet.
  final int leftCents;
  final String currency;
  final String purchaseId;
  final String supplier;

  /// The number the supplier gave the bill.
  final String reference;

  /// Why it cannot be recorded now; null when one press records it.
  final TillBillBlock? block;

  /// The payments of the bill recorded by hand that may be this money.
  final List<TillBillPayment> payments;

  /// The same with its supplier called [name].
  TillBillWaiting called(String name) => TillBillWaiting(
    entryId: entryId,
    day: day,
    leftCents: leftCents,
    currency: currency,
    purchaseId: purchaseId,
    supplier: name,
    reference: reference,
    block: block,
    payments: payments,
  );
}

/// One payment of [TillBillWaiting.payments].
TillBillPayment _payment(Object? json) {
  final r = JsonReader.of(json, context: 'payment recorded by hand');
  return (paymentId: r.string('payment_id'), paidOn: _day(r, 'paid_on'), amountCents: r.integer('amount_cents'));
}

/// A calendar day of the wire at UTC midnight.
DateTime _day(JsonReader r, String key) {
  final d = r.dateTime(key);
  return DateTime.utc(d.year, d.month, d.day);
}

/// Where the bills paid from the drawer are read and recorded.
abstract interface class TillBillsRepository {
  /// Every paid-out of [workspaceId] that names a bill and is not recorded for it whole, the oldest first.
  Future<List<TillBillWaiting>> waiting(String workspaceId);

  /// Records the money of the cash entry [entryId] as a payment of its bill. The same [requestId] again changes nothing.
  Future<TillBillAnswer> settle(String entryId, {required String requestId});

  /// Says that the money of [entryId] is [paymentId], recorded by hand before. The same [requestId] again changes
  /// nothing.
  Future<TillBillAnswer> link(String entryId, {required String paymentId, required String requestId});
}

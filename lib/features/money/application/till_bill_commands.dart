// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about a bill paid from the drawer.
import '../domain/till_bill.dart';

/// Records the money that left a drawer for a bill.
class TillBillCommands {
  const TillBillCommands(this._bills);

  final TillBillsRepository _bills;

  /// Records the money of [bill] as a new payment of it, or, with [payment], as that one recorded by hand before. The
  /// same [requestId] again changes nothing.
  Future<TillBillAnswer> record(TillBillWaiting bill, {required String requestId, TillBillPayment? payment}) =>
      payment == null
      ? _bills.settle(bill.entryId, requestId: requestId)
      : _bills.link(bill.entryId, paymentId: payment.paymentId, requestId: requestId);
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a bank movement has to do with a supplier's money: the refunds money in
// carries, the credits it could pay back, and the bills money out would pay if
// they did not wait. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_line_targets.dart' show BillCandidate;

/// A supplier's credit note as a movement names it: money it paid back
/// ([refundId] set), or money it could pay back.
@immutable
class SupplierRefund {
  const SupplierRefund({
    required this.creditId,
    required this.supplier,
    required this.reference,
    required this.amountCents,
    this.refundId,
    this.payer = false,
  });

  /// One entry of a movement's `supplier_refunds` or `supplier_credit_candidates`.
  factory SupplierRefund.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'supplier refund');
    return SupplierRefund(
      creditId: r.string('credit_id'),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
      amountCents: r.integer('amount_cents'),
      refundId: r.stringOrNull('refund_id'),
      payer: r.boolOr('payer', fallback: false),
    );
  }

  final String creditId;
  final String supplier;

  /// The number of the credit note.
  final String reference;

  /// What the movement pays back of the credit: never more than is left of either.
  final int amountCents;
  final String? refundId;

  /// The movement names this supplier as its payer.
  final bool payer;

  /// This refund with its supplier called [name].
  SupplierRefund called(String name) => SupplierRefund(
    creditId: creditId,
    supplier: name,
    reference: reference,
    amountCents: amountCents,
    refundId: refundId,
    payer: payer,
  );
}

/// Why a bill cannot be paid yet.
enum WaitingBillState { held, pending, draft }

/// A bill of the movement's payee and amount that waits: on hold, for its approval, or still a draft.
@immutable
class WaitingBill {
  const WaitingBill({
    required this.purchaseId,
    required this.supplier,
    required this.reference,
    required this.amountCents,
    required this.state,
    this.holdReason = '',
  });

  /// One entry of a movement's `waiting_bills`; null for a state this build does not know.
  static WaitingBill? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'waiting bill');
    final state = WaitingBillState.values.asNameMap()[r.stringOrNull('state')];
    if (state == null) return null;
    return WaitingBill(
      purchaseId: r.string('purchase_id'),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
      amountCents: r.integer('amount_cents'),
      state: state,
      holdReason: r.stringOr('hold_reason'),
    );
  }

  final String purchaseId;
  final String supplier;
  final String reference;
  final int amountCents;
  final WaitingBillState state;

  /// The code of the hold; empty when the bill is not held.
  final String holdReason;

  /// This bill with its supplier called [name].
  WaitingBill called(String name) => WaitingBill(
    purchaseId: purchaseId,
    supplier: name,
    reference: reference,
    amountCents: amountCents,
    state: state,
    holdReason: holdReason,
  );
}

/// Everything a movement says of a supplier's money; empty from a server that tells none.
@immutable
class BankSupplierMoney {
  const BankSupplierMoney({
    this.refunds = const [],
    this.leftCents = 0,
    this.credits = const [],
    this.waitingBills = const [],
    this.crossedBills = const [],
  });

  /// Read from the movement's own row.
  factory BankSupplierMoney.fromJson(JsonReader r) => BankSupplierMoney(
    refunds: [for (final x in r.list('supplier_refunds')) SupplierRefund.fromJson(x)],
    leftCents: r.intOrNull('supplier_refund_left_cents') ?? 0,
    credits: [for (final x in r.list('supplier_credit_candidates')) SupplierRefund.fromJson(x)],
    waitingBills: [for (final x in r.list('waiting_bills')) ?WaitingBill.fromJson(x)],
    crossedBills: [for (final x in r.list('crossed_bills')) BillCandidate.fromJson(x)],
  );

  /// The refunds money in carries.
  final List<SupplierRefund> refunds;

  /// What no refund took of money in yet.
  final int leftCents;

  /// The credits money in could pay back, the payer's first.
  final List<SupplierRefund> credits;

  /// The bills money out would pay if they did not wait.
  final List<WaitingBill> waitingBills;

  /// The bills a credit note lowered and money out pays all the same, one of its very amount first.
  final List<BillCandidate> crossedBills;

  /// Money in carries a refund, has something left, and another credit of the supplier could take it.
  bool get goesOn => refunds.isNotEmpty && leftCents > 0 && credits.isNotEmpty;

  /// The same with every supplier called what [named] makes of the name.
  BankSupplierMoney called(String Function(String name) named) => BankSupplierMoney(
    refunds: [for (final r in refunds) r.called(named(r.supplier))],
    leftCents: leftCents,
    credits: [for (final c in credits) c.called(named(c.supplier))],
    waitingBills: [for (final b in waitingBills) b.called(named(b.supplier))],
    crossedBills: [for (final b in crossedBills) b.called(named(b.supplier))],
  );
}

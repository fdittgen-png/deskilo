// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 L5 -- the open bills a movement out could pay, as the server lists
// them for the person who may pay them (bank_statement_lines_v1): an
// approved supplier's bill of the movement's currency of which at least
// the movement remains. One of them is suggested, with its reason, when the
// line names that supplier and pays exactly what remains; a person always
// confirms. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../../core/text/collation.dart';

/// An open supplier's bill a movement out may pay.
@immutable
class BillCandidate {
  const BillCandidate({
    required this.obligationId,
    required this.revision,
    required this.supplier,
    required this.amountCents,
    required this.remainingCents,
    this.reference = '',
    this.dueOn,
    this.ibanMatches = false,
  });

  factory BillCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank bill');
    final day = r.dateTimeOrNull('due_on');
    return BillCandidate(
      obligationId: r.string('id'),
      revision: r.integer('revision'),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
      dueOn: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      amountCents: r.integer('amount_cents'),
      remainingCents: r.integer('remaining_cents'),
      ibanMatches: r.boolOr('iban_matches', fallback: false),
    );
  }

  /// The payable of the bill (purchase_obligations.id).
  final String obligationId;

  /// The payable's revision, which the payment names (a stale one is refused).
  final int revision;
  final String supplier;

  /// The supplier's own number of the bill.
  final String reference;
  final DateTime? dueOn;
  final int amountCents;
  final int remainingCents;

  /// The supplier's current IBAN is the one the movement went to.
  final bool ibanMatches;
}

/// Why a bill is suggested for a movement out.
enum BillMatchBasis { iban, name }

/// The bill suggested for a movement of [amountCents] (negative) to
/// [counterpartyName], with why: the only one of [bills] that pays exactly
/// what remains and whose supplier is the one the line names, by its IBAN
/// first, else by its name. Null when none or several fit: the person picks.
({BillCandidate bill, BillMatchBasis basis})? suggestedBill(
  List<BillCandidate> bills, {
  required int amountCents,
  required String counterpartyName,
}) {
  final exact = [for (final b in bills) if (b.remainingCents == -amountCents) b];
  final byIban = [for (final b in exact) if (b.ibanMatches) b];
  if (byIban.length == 1) return (bill: byIban.single, basis: BillMatchBasis.iban);
  if (byIban.length > 1) return null;
  final name = foldForSearch(counterpartyName.trim());
  if (name.isEmpty) return null;
  final byName = [
    for (final b in exact)
      if (b.supplier.trim().isNotEmpty && foldForSearch(b.supplier.trim()) == name) b,
  ];
  return byName.length == 1 ? (bill: byName.single, basis: BillMatchBasis.name) : null;
}

/// #5136 L6 -- a provider's payout money in may be the arrival of, as the
/// server lists it for the person who may say so: of the movement's currency
/// and exact amount, not failed, arrived by no other movement. Also the
/// payout a movement already names.
@immutable
class PayoutCandidate {
  const PayoutCandidate({
    required this.id,
    required this.provider,
    required this.reference,
    required this.amountCents,
    this.arrivalDate,
  });

  factory PayoutCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank payout');
    final day = r.dateTimeOrNull('arrival_date');
    return PayoutCandidate(
      id: r.string('id'),
      provider: r.stringOr('provider'),
      reference: r.stringOr('reference'),
      amountCents: r.integer('amount_cents'),
      arrivalDate: day == null ? null : DateTime.utc(day.year, day.month, day.day),
    );
  }

  /// provider_payouts.id.
  final String id;

  /// The provider's wire name (stripe, paypal, mollie).
  final String provider;

  /// The provider's own id of the payout.
  final String reference;
  final int amountCents;

  /// The day the provider said it arrives; null when it did not say.
  final DateTime? arrivalDate;
}

/// The payout suggested for money in that arrived on [valueDate]: the only
/// one of [payouts] (already of its amount and currency) whose arrival day is
/// within [windowDays] of it. Null when none or several: the person picks.
PayoutCandidate? suggestedPayout(
  List<PayoutCandidate> payouts, {
  required DateTime valueDate,
  required int windowDays,
}) {
  final near = [
    for (final p in payouts)
      if (p.arrivalDate case final day? when day.difference(valueDate).inDays.abs() <= windowDays) p,
  ];
  return near.length == 1 ? near.single : null;
}

/// #5136 L8 -- what a movement set aside is (decision 6 of #5136): it needs
/// no match. Set aside records no expense and balances no transfer.
enum BankSetAsideKind {
  bankFee('bank_fee'),
  tax('tax'),
  ownTransfer('own_transfer'),
  private('private'),
  other('other');

  const BankSetAsideKind(this.wire);

  final String wire;

  /// The kind [wire] names; [other] for one this build does not know.
  static BankSetAsideKind fromWire(String? wire) =>
      values.where((k) => k.wire == wire).firstOrNull ?? other;
}

/// #5136 L8 -- the kind and the note of a movement set aside.
@immutable
class BankSetAside {
  const BankSetAside({required this.kind, this.note = ''});

  factory BankSetAside.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank set aside');
    return BankSetAside(kind: BankSetAsideKind.fromWire(r.stringOrNull('kind')), note: r.stringOr('note'));
  }

  final BankSetAsideKind kind;
  final String note;
}

/// The longest note of a movement set aside (`bank_line_closures.note`).
const int bankSetAsideNoteWidth = 300;

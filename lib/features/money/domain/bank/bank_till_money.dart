// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a bank movement has to do with money that is in the books already: the
// deposits of cash of the tills, those still on their way to the bank, the card
// sales, and the payments recorded by hand that a payment service pays out. Pure
// Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_recorded_payments.dart';
import 'bank_till_cards.dart';

/// The cash one closing of a till sent to the bank, as a movement names it: carried by it already ([matchId] set), or
/// still open.
@immutable
class TillDeposit {
  const TillDeposit({
    required this.sessionId,
    required this.till,
    required this.day,
    required this.amountCents,
    this.leftCents = 0,
    this.matchId,
    this.suggested = false,
  });

  /// One entry of a movement's `till_deposits` or `till_deposit_candidates`.
  factory TillDeposit.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'till deposit');
    final day = r.dateTime('day');
    return TillDeposit(
      sessionId: r.string('session_id'),
      till: r.stringOr('till'),
      day: DateTime.utc(day.year, day.month, day.day),
      amountCents: r.integer('amount_cents'),
      leftCents: r.intOrNull('left_cents') ?? 0,
      matchId: r.stringOrNull('match_id'),
      suggested: r.boolOr('suggested', fallback: false),
    );
  }

  /// The closing of the till that sent the money.
  final String sessionId;

  /// The name of the till.
  final String till;

  /// The business day the money was taken on.
  final DateTime day;

  /// What the movement carries of it; for one still open, what the movement would take.
  final int amountCents;

  /// What of an open one no movement brought yet.
  final int leftCents;

  /// The match; null while the deposit is only offered.
  final String? matchId;

  /// The only open one whose amount and day fit the movement.
  final bool suggested;
}

/// Everything a movement says of money that is in the books already, of the tills or recorded by hand; empty where it
/// says nothing of either.
@immutable
class BankTillMoney {
  const BankTillMoney({
    this.deposits = const [],
    this.candidates = const [],
    this.cards = const BankTillCards(),
    this.recorded = const BankRecordedPayments(),
  });

  /// Read from the movement's own row.
  factory BankTillMoney.fromJson(JsonReader r) => BankTillMoney(
    deposits: [for (final x in r.list('till_deposits')) TillDeposit.fromJson(x)],
    candidates: [for (final x in r.list('till_deposit_candidates')) TillDeposit.fromJson(x)],
    cards: BankTillCards.fromJson(r),
    recorded: BankRecordedPayments.fromJson(r),
  );

  /// The deposits money in carries.
  final List<TillDeposit> deposits;

  /// The deposits still on their way that money in could be, the likeliest first.
  final List<TillDeposit> candidates;

  /// The card sales the movement paid, and those it could pay.
  final BankTillCards cards;

  /// The payments recorded by hand the movement paid out, and those it could hold.
  final BankRecordedPayments recorded;

  /// Whether the movement carries cash of a till.
  bool get carriesCash => deposits.isNotEmpty;

  /// Whether the movement carries such money: what is left of it is then more of it or an income, never a payment of an
  /// invoice.
  bool get carries => carriesCash || cards.carries || recorded.carries;

  /// Whether another closing could take what is left of a movement that carries one: the server offers none once nothing
  /// is left.
  bool get goesOn => carries && candidates.isNotEmpty;

  /// What the deposits, the card sales and the payments took of the movement, together.
  int get depositedCents => deposits.fold(cards.paidCents + recorded.takenCents, (sum, d) => sum + d.amountCents);

  /// This with other [cards].
  BankTillMoney withCards(BankTillCards cards) =>
      BankTillMoney(deposits: deposits, candidates: candidates, cards: cards, recorded: recorded);

  /// This with other [recorded] payments.
  BankTillMoney withRecorded(BankRecordedPayments recorded) =>
      BankTillMoney(deposits: deposits, candidates: candidates, cards: cards, recorded: recorded);

  /// The one a person most likely wants; null when none stands out.
  TillDeposit? get suggested => candidates.where((d) => d.suggested).firstOrNull;
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a bank movement has to do with the money of the tills: the deposits of
// cash money in carries, those still on their way to the bank, and the card
// sales. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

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

/// Everything a movement says of the money of the tills; empty for a business without a till.
@immutable
class BankTillMoney {
  const BankTillMoney({this.deposits = const [], this.candidates = const [], this.cards = const BankTillCards()});

  /// Read from the movement's own row.
  factory BankTillMoney.fromJson(JsonReader r) => BankTillMoney(
    deposits: [for (final x in r.list('till_deposits')) TillDeposit.fromJson(x)],
    candidates: [for (final x in r.list('till_deposit_candidates')) TillDeposit.fromJson(x)],
    cards: BankTillCards.fromJson(r),
  );

  /// The deposits money in carries.
  final List<TillDeposit> deposits;

  /// The deposits still on their way that money in could be, the likeliest first.
  final List<TillDeposit> candidates;

  /// The card sales the movement paid, and those it could pay.
  final BankTillCards cards;

  /// Whether the movement carries cash of a till.
  bool get carriesCash => deposits.isNotEmpty;

  /// Whether the movement carries money of a till: what is left of it is then more of it or an income, never a payment
  /// of an invoice.
  bool get carries => carriesCash || cards.carries;

  /// Whether another closing could take what is left of a movement that carries one: the server offers none once nothing
  /// is left.
  bool get goesOn => carries && candidates.isNotEmpty;

  /// What the deposits and the card sales took of the movement, together.
  int get depositedCents => deposits.fold(cards.paidCents, (sum, d) => sum + d.amountCents);

  /// This with other [cards].
  BankTillMoney withCards(BankTillCards cards) => BankTillMoney(deposits: deposits, candidates: candidates, cards: cards);

  /// The one a person most likely wants; null when none stands out.
  TillDeposit? get suggested => candidates.where((d) => d.suggested).firstOrNull;
}

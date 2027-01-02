// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card sales and the meal vouchers of the tills and the bank movements that pay them: the days a
// movement paid, and those the bank has not paid yet. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The card sales, or the meal vouchers, of one day at one till, as a movement names them: paid by it ([matchId] set), or still open.
@immutable
class TillCardDay {
  const TillCardDay({required this.day, required this.cents, this.tillId, this.till = '', this.matchId, this.kind = card});

  /// One entry of a movement's `till_cards` (what it paid) or `till_card_candidates` (what is still open).
  factory TillCardDay.fromJson(Object? json, {required bool paid}) {
    final r = JsonReader.of(json, context: 'till card day');
    final day = r.dateTime('day');
    return TillCardDay(
      day: DateTime.utc(day.year, day.month, day.day),
      cents: r.integer(paid ? 'amount_cents' : 'left_cents'),
      tillId: r.stringOrNull('till_id'),
      till: r.stringOr('till'),
      matchId: r.stringOrNull('match_id'),
      kind: r.stringOr('kind', card),
    );
  }

  /// The [kind] of card sales.
  static const card = 'card';

  /// The [kind] of meal vouchers, which the voucher company pays.
  static const mealVoucher = 'meal_voucher';

  /// Who owes the money: [card] or [mealVoucher]; sent back as it was read.
  final String kind;

  /// The business day of the sales.
  final DateTime day;

  /// What the movement paid of the day, or what is still open of it; below zero where more was given back than sold.
  final int cents;

  /// The till; null for card sales made without one.
  final String? tillId;

  /// The name of the till; empty without one.
  final String till;

  /// The match; null while the day is only offered.
  final String? matchId;

  /// The day as the server writes it.
  String get dayText => day.toIso8601String().substring(0, 10);

  /// Names this day of this till and way of paying among all others.
  String get key => '${tillId ?? 'none'}-$dayText${kind == card ? '' : '-$kind'}';

  /// The day as it is sent to be matched, with the amount the person saw: the server refuses it once that changed.
  Map<String, Object?> toJson() => {'till_id': tillId, 'day': dayText, 'kind': kind, 'left_cents': cents};
}

/// Everything a movement says of card sales; empty for a business without them and from a server that does not know them.
@immutable
class BankTillCards {
  const BankTillCards({this.days = const [], this.candidates = const []});

  /// Read from the movement's own row.
  factory BankTillCards.fromJson(JsonReader r) => BankTillCards(
    days: [for (final x in r.list('till_cards')) TillCardDay.fromJson(x, paid: true)],
    candidates: [for (final x in r.list('till_card_candidates')) TillCardDay.fromJson(x, paid: false)],
  );

  /// The days the movement paid.
  final List<TillCardDay> days;

  /// The days the bank has not paid yet that this movement could be, the oldest first.
  final List<TillCardDay> candidates;

  /// Whether the movement paid card sales.
  bool get carries => days.isNotEmpty;

  /// What the days took of the movement, together.
  int get paidCents => totalCents(days);

  /// The sum of [days], those below zero with their minus.
  static int totalCents(Iterable<TillCardDay> days) => days.fold(0, (sum, d) => sum + d.cents);

  /// The days that follow each other and make exactly [cents], at one till or at all of them; empty when none do or
  /// when several choices would: then the person chooses.
  List<TillCardDay> exactly(int cents) {
    final found = <String, List<TillCardDay>>{};
    final tills = {for (final d in candidates) d.tillId};
    for (final list in [candidates, for (final t in tills) [for (final d in candidates) if (d.tillId == t) d]]) {
      for (var from = 0; from < list.length; from++) {
        var sum = 0;
        for (var to = from; to < list.length; to++) {
          sum += list[to].cents;
          // a run of all tills holds whole days only
          final whole = (from == 0 || list[from - 1].day != list[from].day) &&
              (to == list.length - 1 || list[to + 1].day != list[to].day);
          if (sum != cents || !whole) continue;
          final run = list.sublist(from, to + 1);
          found[(run.map((d) => d.key).toList()..sort()).join('|')] = run;
        }
      }
    }
    return found.length == 1 ? found.values.single : const [];
  }
}

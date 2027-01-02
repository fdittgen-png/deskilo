// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card sales of the tills that the Demo's bank pays, with the rules and the refusals of
// match_bank_line_till_cards_v1 and unmatch_bank_line_till_cards_v1.
import '../../codes/dk_code.dart';
import 'bank_line_entries.dart';
import 'bank_line_receipts.dart';
import 'bank_till_deposits.dart';
import 'bank_unmatch_in.dart' show demoBooksClosedOn;
import 'demo_bank_domain.dart';

/// The card sales of the tills on the Demo's bank movements.
mixin DemoBankTillCards on DemoBankTillDeposits, DemoBankLineEntries {
  /// The card sales of each closed day and till, less what was given back, wired by the space.
  List<TillCardDay> Function() tillCardSales = () => const [];

  /// How many days before a movement its card sales are offered, as the setting of the business says.
  int Function() cardDaysOffered = () => 62;

  /// What each request asked: the same id for something else is refused.
  final _cardRequests = <String, String>{};

  /// What no movement paid yet of the card sales of [day].
  int _leftOf(TillCardDay day) => allLines
      .expand((l) => l.tillMoney.cards.days)
      .where((p) => p.key == day.key)
      .fold(day.cents, (left, p) => left - p.cents);

  /// The days with card sales the bank has not paid whole, the oldest first.
  List<TillCardDay> _openCards() => [
    for (final d in [...tillCardSales()]..sort((a, b) => a.day.compareTo(b.day)))
      if (_leftOf(d) case final left when left != 0)
        TillCardDay(day: d.day, cents: left, tillId: d.tillId, till: d.till, kind: d.kind),
  ];

  /// [line] with the card sales it could be; none where it is not open or in another currency than the tills.
  StoredBankLine withTillCards(StoredBankLine line) {
    final money = line.tillMoney;
    final day = line.bookingDate.isAfter(line.valueDate) ? line.bookingDate : line.valueDate;
    final open = line.isMoneyIn && line.status == BankLineStatus.open && receiptsOf(line).isEmpty &&
        line.supplierMoney.refunds.isEmpty && line.currency == tillCurrency() && mayUnmatch();
    return line.copyWith(
      tillMoney: money.withCards(BankTillCards(
        days: money.cards.days,
        candidates: [
          if (open)
            for (final d in _openCards())
              if (!d.day.isAfter(day) && day.difference(d.day).inDays <= cardDaysOffered()) d,
        ],
      )),
    );
  }

  /// The movement [lineId] for who matches money in, and whether [requestId] did [asked] to it before.
  ({StoredBankLine line, bool done}) _cardsAsked(String lineId, String requestId, String asked) {
    if (!mayUnmatch()) demoBankRefuse(DkCode.dkn01, 'you may not do this for the bank statements');
    final before = _cardRequests[requestId];
    if (before != null && before != asked) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    return (line: lineOf(lineId), done: before != null);
  }

  /// Refuses with [code] for [reason] of [field], as the server's detail names them.
  Never _refuseCards(String code, String field, String reason, [Map<String, Object?> more = const {}]) =>
      demoBankRefuse(code, 'card takings: $field $reason', detail: {'field': field, 'reason': reason, ...more});

  /// Refuses a movement no card sales can be closed with, whichever days are chosen.
  void _requirePayable(StoredBankLine line) {
    if (!line.isMoneyIn) _refuseCards(DkCode.dkb02, 'line', 'money_out');
    if (line.supplierMoney.refunds.isNotEmpty) _refuseCards(DkCode.dkb01, 'line', 'supplier_refund');
    if (line.status != BankLineStatus.open || receiptsOf(line).isNotEmpty) {
      _refuseCards(DkCode.dkb01, 'line', 'not_open');
    }
    if (line.currency != tillCurrency()) _refuseCards(DkCode.dkb02, 'currency', 'not_the_tills');
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb08, 'a closed period', detail: {'what': 'till_cards'});
    }
  }

  /// Writes [days], paid by [line] or taken back from it, where the books read them.
  void _post(StoredBankLine line, List<TillCardDay> days) => money.cardsPaid.addAll([
    for (final d in days)
      (
        id: d.matchId!,
        tillId: d.tillId,
        day: d.day,
        kind: d.kind,
        cents: d.cents,
        receivedOn: line.valueDate,
        reference: line.reference,
      ),
  ]);

  @override
  Future<BankLineStatus?> matchTillCards(
    String lineId, {
    required List<TillCardDay> days,
    required bool restOpen,
    required String requestId,
    int? feeCents,
  }) async {
    final asked = 'match $lineId ${[for (final d in days) '${d.key}=${d.cents}'].join(',')} $feeCents $restOpen';
    final (:line, :done) = _cardsAsked(lineId, requestId, asked);
    if (done) return line.status;
    _requirePayable(line);
    if (days.isEmpty) _refuseCards(DkCode.dkb02, 'card_days', 'required');
    final open = {for (final d in _openCards()) d.key: d.cents};
    if (days.any((d) => open[d.key] != d.cents)) _refuseCards(DkCode.dkb02, 'card_days', 'changed');
    final sum = BankTillCards.totalCents(days);
    var rest = leftOnLine(line) + (feeCents ?? 0);
    if (rest > sum) _refuseCards(DkCode.dkb02, 'card_days', 'too_much', {'open_cents': sum, 'over_cents': rest - sum});
    if (rest < sum && !restOpen) _refuseCards(DkCode.dkb02, 'card_days', 'difference', {'short_cents': sum - rest});
    if (feeCents != null) {
      final charges = (await entryCategories())
          .where((c) => c.code == BuiltInExpenseCategory.bankCharges && !c.retired)
          .firstOrNull;
      if (charges == null) _refuseCards(DkCode.dkb02, 'fee', 'no_bank_charges');
      await bookLine(lineId, note: '', requestId: '$requestId:fee', categoryId: charges.id, feeCents: feeCents);
    }
    _cardRequests[requestId] = asked;
    // days below zero first and whole, then the oldest: what is not enough for all stays open on the latest
    final order = [...days]..sort((a, b) {
      final below = (a.cents > 0 ? 1 : 0).compareTo(b.cents > 0 ? 1 : 0);
      return below != 0 ? below : a.day.compareTo(b.day);
    });
    final paid = <TillCardDay>[];
    for (final d in order) {
      final take = d.cents < rest ? d.cents : rest;
      if (take != 0) {
        final matchId = newId('till-cards');
        paid.add(TillCardDay(day: d.day, cents: take, tillId: d.tillId, till: d.till, kind: d.kind, matchId: matchId));
      }
      rest -= take;
    }
    paid.sort((a, b) => a.day.compareTo(b.day));
    _post(line, paid);
    return changeLine(
      lineId,
      (l) => l.copyWith(
        status: BankLineStatus.matched,
        supplierMoney: const BankSupplierMoney(),
        tillMoney: l.tillMoney.withCards(BankTillCards(days: paid)),
      ),
    );
  }

  @override
  Future<BankLineStatus?> unmatchTillCards(String lineId, {required String reason, required String requestId}) async {
    final asked = 'unmatch $lineId ${reason.trim()}';
    final (:line, :done) = _cardsAsked(lineId, requestId, asked);
    if (done) return line.status;
    if (reason.trim().isEmpty) _refuseCards(DkCode.dkb02, 'reason', 'required');
    if (!line.tillMoney.cards.carries) _refuseCards(DkCode.dkb01, 'line', 'no_card_days');
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb06, 'a closed period', detail: {'what': 'till_cards'});
    }
    _cardRequests[requestId] = asked;
    _post(line, [
      for (final d in line.tillMoney.cards.days)
        TillCardDay(
          day: d.day,
          cents: -d.cents,
          tillId: d.tillId,
          till: d.till,
          kind: d.kind,
          matchId: newId('till-cards'),
        ),
    ]);
    changeLine(
      lineId,
      (l) => l.copyWith(status: BankLineStatus.open, tillMoney: l.tillMoney.withCards(const BankTillCards())),
    );
    // the days let go first: until then they need the charge
    for (final e in line.booked.entries) {
      if (e.kind == BankEntryKind.fee) {
        await unbookLine(lineId, reason: reason, requestId: '$requestId:${e.id}', entryId: e.id);
      }
    }
    return lineOf(lineId).status;
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the review of a movement proposes: which invoices it pays, why each
// one fits, what else can be added, and what a movement out paid.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show compareDocumentNumbers;
import 'package:meta/meta.dart';

import '../../../../core/text/collation.dart';
import 'bank_match.dart';
import 'bank_records.dart';
import 'bank_split_plan.dart';
import 'bank_spread_proposal.dart';

/// Why a document fits a movement; the page writes the words.
enum BankCandidateMark { amountEqual, numberInText, referenceEqual, samePayer }

/// The marks of one candidate and how many days lie between it and the movement.
@immutable
class BankCandidateMarks {
  const BankCandidateMarks(this.marks, {required this.daysApart});

  /// Why [invoice] fits [line], of which [freeCents] can still be spent.
  factory BankCandidateMarks.of(StoredBankLine line, OpenInvoice invoice, {required int freeCents}) =>
      BankCandidateMarks({
        if (invoice.dueCents == freeCents) BankCandidateMark.amountEqual,
        if (bankTextNames(line, invoice.number)) BankCandidateMark.numberInText,
        if (bankReferenceNames(line, invoice)) BankCandidateMark.referenceEqual,
        if (bankPayerResembles(line, invoice.memberName)) BankCandidateMark.samePayer,
      }, daysApart: _daysBetween(invoice.issuedAt, line.bookingDate));

  final Set<BankCandidateMark> marks;

  /// Whole days between the document and the movement, whichever came first.
  final int daysApart;

  bool has(BankCandidateMark mark) => marks.contains(mark);
}

/// The calendar days between [a] and [b]; the hour of neither counts.
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

/// The invoices a movement in could pay, the best first, and the plan it starts with.
@immutable
class BankSplitProposal {
  const BankSplitProposal({required this.candidates, required this.plan});

  /// What [line] could pay of [open]. Invoices it names by number or reference
  /// come first, then the others of the same payer, each oldest first. The
  /// plan holds a set of them only when it adds up to exactly what is free.
  /// Where the bank names no customer of the business, that set may be of
  /// several ([bankSpreadSet]).
  factory BankSplitProposal.of(StoredBankLine line, List<OpenInvoice> open) {
    final empty = BankSplitPlan.of(line);
    final free = empty.freeCents;
    if (!line.isMoneyIn || line.tillMoney.carries || free <= 0) return BankSplitProposal(candidates: const [], plan: empty);
    final payable = _oldestFirst([
      for (final i in open)
        if (i.currency == line.currency) i,
    ]);
    final named = [
      for (final i in payable)
        if (bankTextNames(line, i.number) || bankReferenceNames(line, i)) i,
    ];
    // who pays: the customer of the named invoices, else whoever is called as the bank says
    final payers = {
      for (final i in named.isNotEmpty ? named : payable)
        if (named.isNotEmpty || bankPayerResembles(line, i.memberName)) i.memberId,
    };
    final others = [
      for (final i in payable)
        if (payers.contains(i.memberId) && !named.contains(i)) i,
    ];
    // two customers of one name, or numbers of two customers: a person decides who paid
    final chosen = switch (payers.length) {
      0 => bankSpreadSet(line, payable, freeCents: free),
      1 => _exactSet(named, others, free),
      _ => const <OpenInvoice>[],
    };
    return BankSplitProposal(
      candidates: [...named, ...others, if (payers.isEmpty) ...chosen],
      plan: chosen.fold(empty, (plan, i) => plan.add(i)),
    );
  }

  final List<OpenInvoice> candidates;

  /// Empty when no set adds up exactly.
  final BankSplitPlan plan;

  bool get isChosen => plan.parts.isNotEmpty;
}

/// How many of the payer's other invoices a set is looked for in, the oldest first.
const int _searchedInvoices = 12;

/// How many of them one set may take. Twelve invoices have at most 793 sets of
/// up to four, which is searched at once on a phone; and the more invoices are
/// added up, the more often a sum fits by chance.
const int _addedInvoices = 4;

/// All of [named] with the fewest of [others] that together owe exactly
/// [free]; empty when none do, or when two sets of one size do: which one was
/// meant is not known then.
List<OpenInvoice> _exactSet(List<OpenInvoice> named, List<OpenInvoice> others, int free) {
  final rest = free - named.fold<int>(0, (sum, i) => sum + i.dueCents);
  if (rest == 0) return named;
  if (rest < 0) return const [];
  final pool = others.take(_searchedInvoices).toList();
  for (var size = 1; size <= _addedInvoices; size++) {
    final found = <List<OpenInvoice>>[];
    void search(int from, int left, List<OpenInvoice> taken) {
      if (taken.length == size) {
        if (left == 0) found.add(taken);
        return;
      }
      for (var n = from; n < pool.length && found.length < 2; n++) {
        if (pool[n].dueCents <= left) search(n + 1, left - pool[n].dueCents, [...taken, pool[n]]);
      }
    }

    search(0, rest, const []);
    if (found.isNotEmpty) return found.length == 1 ? [...named, ...found.single] : const [];
  }
  return const [];
}

/// [invoices] by the day they were issued, then by number.
List<OpenInvoice> _oldestFirst(Iterable<OpenInvoice> invoices) => invoices.toList()
  ..sort((a, b) {
    final day = a.issuedAt.compareTo(b.issuedAt);
    return day != 0 ? day : compareDocumentNumbers(a.number, b.number);
  });

/// The invoices of one customer in a list.
typedef BankCustomerInvoices = ({String customerId, String customerName, List<OpenInvoice> invoices});

/// What 'Add another invoice' lists for [plan]: the invoices of [open] that can
/// join it and whose number or customer holds [query], or whose amount starts
/// with it as [amountsOf] writes it, oldest first. They are
/// grouped by the customer's id: two customers of one name are two groups.
List<BankCustomerInvoices> addableInvoices(BankSplitPlan plan, List<OpenInvoice> open, {
  String query = '',
  List<String> Function(OpenInvoice invoice)? amountsOf,
}) {
  final wanted = foldForSearch(query.trim());
  final groups = <String, List<OpenInvoice>>{};
  for (final i in _oldestFirst(open)) {
    if (plan.refusalOf(i) != null) continue;
    if (foldForSearch(i.number).contains(wanted) ||
        foldForSearch(i.memberName).contains(wanted) ||
        (amountsOf?.call(i) ?? const []).any((amount) => amount.startsWith(query.trim()))) {
      (groups[i.memberId] ??= []).add(i);
    }
  }
  return [
    for (final MapEntry(:key, :value) in groups.entries)
      (customerId: key, customerName: value.first.memberName, invoices: value),
  ];
}

/// What a movement out is proposed to have paid: a bill or a refund, never both.
@immutable
class BankOutProposal {
  const BankOutProposal({this.bill, this.refund, this.chosen = false});

  /// What [item], open money out, most likely paid. A bill or a refund whose
  /// number stands in the text is chosen; one that only has the amount is
  /// proposed. Two that fit equally well propose nothing.
  factory BankOutProposal.of(BankWorkItem item) {
    final line = item.line;
    if (line.isMoneyIn || line.status != BankLineStatus.open) return const BankOutProposal();
    final bills = [
      for (final b in line.billCandidates)
        if (bankTextNames(line, b.reference)) b,
    ];
    // each refund offered has the amount of the movement already
    final refunds = [
      for (final r in line.refundCandidates)
        if (bankTextNames(line, r.number)) r,
    ];
    if (bills.length + refunds.length > 1) return const BankOutProposal();
    if (bills.length + refunds.length == 1) {
      return BankOutProposal(bill: bills.firstOrNull, refund: refunds.firstOrNull, chosen: true);
    }
    if (item.suggestedBill case final s?) return BankOutProposal(bill: s.bill);
    return BankOutProposal(refund: line.refundCandidates.length == 1 ? line.refundCandidates.single : null);
  }

  final BillCandidate? bill;
  final RefundCandidate? refund;

  /// Whether the review opens with it ticked.
  final bool chosen;
}

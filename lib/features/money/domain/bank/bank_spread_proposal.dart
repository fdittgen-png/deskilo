// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices of several customers that one movement in holds together, as the payout of a card terminal does. It is
// a proposal a person confirms, so it is made only where nothing else could be meant.
import 'bank_match.dart';
import 'bank_records.dart';

/// How many invoices a set is looked for in. All sets of 24 are compared as two halves of 12, 4,096 sums each, which a
/// phone adds up while it draws the page. Of more invoices nothing is proposed: with them a sum fits in several ways.
const int bankSpreadSearched = 24;

/// How many invoices one proposal may hold: more than eight names are not checked with one look before Confirm.
const int bankSpreadLargest = 8;

/// The two or more invoices of [open] that together owe exactly the [freeCents] of [line]: of its currency, issued on
/// its day or the day before, each with all it still owes. Empty unless there is exactly one way to add up, and for a
/// movement that is something else already: a payment a customer declared, a provider's payout, or the payment of one
/// customer.
List<OpenInvoice> bankSpreadSet(StoredBankLine line, List<OpenInvoice> open, {required int freeCents}) {
  final mayBeSpread = line.status == BankLineStatus.open || line.leftOnLineCents > 0;
  if (!mayBeSpread || line.declaredCandidates.isNotEmpty || line.payoutCandidates.isNotEmpty) return const [];
  final paid = {for (final a in line.allocations) a.invoiceId};
  final pool = [
    for (final i in open)
      if (i.currency == line.currency && i.dueCents > 0 && i.dueCents <= freeCents && !paid.contains(i.id) && _isOfTheDay(i, line)) i,
  ];
  if (pool.length < 2 || pool.length > bankSpreadSearched) return const [];
  final found = _onlySet(pool, freeCents);
  return found.length < 2 || found.length > bankSpreadLargest ? const [] : found;
}

/// Whether [invoice] was issued on the day of [line] or the day before.
bool _isOfTheDay(OpenInvoice invoice, StoredBankLine line) {
  final (a, b) = (invoice.issuedAt, line.bookingDate);
  final days = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return days == 0 || days == 1;
}

/// The one set of [pool] that owes exactly [free]; empty when there is none, or a second one. Every set is a set of the
/// first half and one of the second, so the sums of the halves are compared instead of all sets.
List<OpenInvoice> _onlySet(List<OpenInvoice> pool, int free) {
  final middle = pool.length ~/ 2;
  final (first, second) = (pool.sublist(0, middle), pool.sublist(middle));
  final byFirst = <int, List<int>>{};
  for (final (set, sum) in _sums(first).indexed) {
    (byFirst[sum] ??= []).add(set);
  }
  ({int first, int second})? only;
  for (final (set, sum) in _sums(second).indexed) {
    for (final other in byFirst[free - sum] ?? const <int>[]) {
      if (only != null) return const [];
      only = (first: other, second: set);
    }
  }
  if (only == null) return const [];
  return [..._membersOf(first, only.first), ..._membersOf(second, only.second)];
}

/// What each set of [invoices] owes, by the number whose bits say which invoices are in it.
List<int> _sums(List<OpenInvoice> invoices) {
  final sums = [0];
  for (final i in invoices) {
    sums.addAll([for (final sum in sums) sum + i.dueCents]);
  }
  return sums;
}

/// The invoices whose bit is set in [set].
Iterable<OpenInvoice> _membersOf(List<OpenInvoice> invoices, int set) => [
  for (final (n, i) in invoices.indexed)
    if (set >> n & 1 == 1) i,
];

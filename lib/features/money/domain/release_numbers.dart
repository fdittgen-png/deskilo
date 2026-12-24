// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which payment of an invoice, or part of a credit note's refund, each release of its tax follows. The entries of a file
// are named by that number, so a payment recorded later never changes the name of an earlier release.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// The number of the release of [i]'s tax on each of [days], given its match [m]: that of the payment of the day,
/// counted as recorded, the lowest where a day has several. A day without a payment is numbered behind the payments of
/// the days before it.
Map<DateTime, int> releaseNumbers(Invoice i, InvoiceMatch? m, Iterable<DateTime> days) {
  final paid = <DateTime, int>{};
  for (final (:on, :part) in _payments(i, m)) {
    final day = DateTime(on.year, on.month, on.day);
    final seen = paid[day];
    if (seen == null || part < seen) paid[day] = part;
  }
  final highest = <DateTime, int>{};
  for (final (:on, :part) in _payments(i, m)) {
    final day = DateTime(on.year, on.month, on.day);
    if (part > (highest[day] ?? 0)) highest[day] = part;
  }
  int behind(DateTime day) => highest.entries
      .where((e) => e.key.isBefore(day))
      .fold(1, (n, e) => e.value >= n ? e.value + 1 : n);
  return {for (final day in days) day: paid[day] ?? behind(day)};
}

/// The payments of [i], or the parts paid back or kept as credit of a credit note, each with its number as recorded.
List<({DateTime on, int part})> _payments(Invoice i, InvoiceMatch? m) {
  if (m == null || m.pending) return const [];
  if (m.refunds.isEmpty) return [for (final p in moneyMovesOf(i, m)) (on: p.on, part: p.part)];
  // What no part explains was paid before any part was told: it is the first.
  final told = m.refunds.fold(0, (sum, r) => sum + r.amountCents);
  final before = refundedCents(i, m) > told ? 1 : 0;
  return [
    if (before == 1) (on: m.matchedAt, part: 1),
    for (final (n, r) in refundsAsRecorded(m.refunds).indexed) (on: r.paidAt, part: before + n + 1),
  ];
}

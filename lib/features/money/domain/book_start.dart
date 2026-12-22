// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From which day the accounts of a business apply, so the first document it
// ever wrote is booked, and which documents an existing chart leaves out.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'book_chart.dart';

/// The day the accounts apply from: the start of the fiscal year holding the
/// first of [documentDays] ([today] when there is none), moved past the last
/// period still closed, whose books never change.
DateTime bookStartDay({
  required Iterable<DateTime> documentDays,
  required DateTime today,
  int fiscalMonth = 1,
  int fiscalDay = 1,
  List<BookPeriod> periods = const [],
}) {
  final first = documentDays.fold(today, (a, b) => b.isBefore(a) ? b : a);
  var start = DateTime(first.year, fiscalMonth, fiscalDay);
  if (first.isBefore(start)) start = DateTime(first.year - 1, fiscalMonth, fiscalDay);
  for (final p in periods) {
    if (p.reopenedAt != null || p.to.isBefore(start)) continue;
    start = DateTime(p.to.year, p.to.month, p.to.day + 1);
  }
  return start;
}

/// The documents between [start] and the first day every required kind of
/// entry of [siteId] has an account; null when none is left out, or when the
/// chart is not complete on any day yet (it is then finished, not moved).
({int count, DateTime before})? documentsBeforeAccounts({
  required List<BookMapping> mappings,
  required String siteId,
  required DateTime start,
  required Iterable<DateTime> documentDays,
}) {
  final days = {for (final m in mappings) if (m.issuerSiteId == siteId) m.effectiveFrom}.toList()..sort();
  final complete = days.where((d) => missingForLocalBook(mappings, siteId, d).isEmpty).firstOrNull;
  if (complete == null) return null;
  final before = DateTime(complete.year, complete.month, complete.day);
  final count = documentDays.where((d) => !d.isBefore(start) && d.isBefore(before)).length;
  return count == 0 ? null : (count: count, before: before);
}

/// The first version of each kind of entry of [siteId] that starts after
/// [start]: what is mapped again from [start], to the same account.
List<BookMapping> mappingsToMove(List<BookMapping> mappings, String siteId, DateTime start) {
  final first = <String, BookMapping>{};
  for (final m in mappings.where((m) => m.issuerSiteId == siteId)) {
    final kind = '${m.role.wire}:${m.qualifier}';
    if (first[kind] case final known? when !m.effectiveFrom.isBefore(known.effectiveFrom)) continue;
    first[kind] = m;
  }
  final day = DateTime.utc(start.year, start.month, start.day);
  return [
    for (final m in first.values)
      if (DateTime.utc(m.effectiveFrom.year, m.effectiveFrom.month, m.effectiveFrom.day).isAfter(day)) m,
  ];
}

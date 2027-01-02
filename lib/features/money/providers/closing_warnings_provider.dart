// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an owner should know before they close a period of the books: the fees and uses of its months that no invoice holds,
// as the billing assistant lists them, and how many differences the check of those days finds. What could not be read is
// unknown and never zero.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/period_check.dart' show PeriodCheckVerdict;
import 'invoicing_overview_providers.dart';
import 'money_workspace_seam.dart';
import 'period_check_providers.dart';

/// The days an owner is about to close in a business, both included.
typedef ClosingDays = ({String workspaceId, DateTime from, DateTime to});

/// How many differences a check lists. Not [known] when a part of it could not be checked.
typedef ClosingDifferences = ({int count, bool known});

/// The months that [days] touch, each `yyyy-MM`.
List<String> monthsOf(ClosingDays days) => [
  for (var m = DateTime(days.from.year, days.from.month); !m.isAfter(days.to); m = DateTime(m.year, m.month + 1))
    yearMonth(m.year, m.month),
];

/// The fees and uses of the months of a period that no invoice holds: cents for people, and not known when a bill of them
/// could not be read. A credit, such as an expense to pay back, takes nothing away: it would hide the fee of somebody else.
final closingOpenFeesProvider = FutureProvider.autoDispose
    .family<({int people, int cents, bool known}), ClosingDays>((ref, days) async {
  final people = <String>{};
  var cents = 0;
  var known = true;
  final List<MonthToInvoice> months;
  try {
    months = await Future.wait([
      for (final period in monthsOf(days))
        ref.watch(monthToInvoiceProvider((workspaceId: days.workspaceId, period: period)).future),
    ]);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'closing: what is not invoiced was not read', error: e, stackTrace: st);
    return (people: 0, cents: 0, known: false);
  }
  for (final month in months) {
    people.addAll(month.charges.keys);
    cents += month.charges.values.fold(0, (sum, e) => sum + e);
    known = known && month.unchecked.isEmpty;
  }
  return (people: people.length, cents: cents, known: known);
}, name: 'closingOpenFeesProvider');

/// The differences the check of a period finds, over the books of every site of the business.
final closingDifferencesProvider = FutureProvider.autoDispose.family<ClosingDifferences, ClosingDays>((ref, days) async {
  var count = 0;
  var known = true;
  try {
    final reader = ref.watch(periodCheckReaderProvider);
    final sites = await ref.watch(sitesProvider.future);
    known = sites.isNotEmpty;
    for (final site in sites) {
      final check = await reader.read(days.workspaceId, site.id, days.from, days.to);
      count += check.differenceCount;
      known = known && check.verdict != PeriodCheckVerdict.notChecked;
    }
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'closing: the check was not read', error: e, stackTrace: st);
    known = false;
  }
  return (count: count, known: known);
}, name: 'closingDifferencesProvider');

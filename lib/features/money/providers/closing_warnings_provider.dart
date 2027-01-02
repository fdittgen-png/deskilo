// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an owner should know before they close a period of the books: the fees and uses of its months that no invoice holds,
// as the billing assistant lists them, and how many differences the check of those days finds. What could not be read is
// unknown and never zero.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/period_check.dart' show PeriodCheckVerdict;
import 'invoicing_overview_providers.dart';
import 'period_check_providers.dart';

/// The days an owner is about to close in a business, both included.
typedef ClosingDays = ({String workspaceId, DateTime from, DateTime to});

/// What no invoice holds: [cents] for [people]. Not [known] when a bill of them could not be read.
typedef OpenFees = ({int people, int cents, bool known});

/// How many differences a check lists. Not [known] when a part of it could not be checked.
typedef ClosingDifferences = ({int count, bool known});

/// The months that [days] touch, each `yyyy-MM`.
List<String> monthsOf(ClosingDays days) => [
  for (var m = DateTime(days.from.year, days.from.month); !m.isAfter(days.to); m = DateTime(m.year, m.month + 1))
    yearMonth(m.year, m.month),
];

/// The fees and uses of the months of a period that are not invoiced, month after month. A read that fails is its error.
final closingOpenFeesProvider = FutureProvider.autoDispose.family<OpenFees, ClosingDays>((ref, days) async {
  final people = <String>{};
  var cents = 0;
  var known = true;
  for (final period in monthsOf(days)) {
    final month = await ref.watch(monthToInvoiceProvider((workspaceId: days.workspaceId, period: period)).future);
    people.addAll(month.toInvoice.map((e) => e.memberId));
    cents += month.toInvoice.fold(0, (sum, e) => sum + e.totalCents);
    known = known && month.unchecked.isEmpty;
  }
  return (people: people.length, cents: cents, known: known);
}, name: 'closingOpenFeesProvider');

/// The differences the check of a period finds, over the books of every site of the business.
final closingDifferencesProvider = FutureProvider.autoDispose.family<ClosingDifferences, ClosingDays>((ref, days) async {
  final reader = ref.watch(periodCheckReaderProvider);
  final sites = await ref.watch(sitesProvider.future);
  var count = 0;
  var known = sites.isNotEmpty;
  for (final site in sites) {
    try {
      final check = await reader.read(days.workspaceId, site.id, days.from, days.to);
      count += check.differenceCount;
      known = known && check.verdict != PeriodCheckVerdict.notChecked;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'closing: the check of a site was not read', error: e, stackTrace: st);
      known = false;
    }
  }
  return (count: count, known: known);
}, name: 'closingDifferencesProvider');

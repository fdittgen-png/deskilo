// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4161 (B) -- the business day of an instant, from the workspace's own
// calendar (its context), never the process-wide static. Before the context
// is ready the day of the instant in UTC stands in, which is only ever shown
// for a moment.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/business_calendar.dart' show businessAt;
import '../../../core/time/clock.dart';
import '../../workspace/providers/workspace_providers.dart';

/// The day [instant] falls on in the business's calendar.
DateTime stockDayOf(WidgetRef ref, DateTime instant) {
  final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
  final utc = instant.toUtc();
  return calendar?.dateOf(instant) ?? DateTime(utc.year, utc.month, utc.day);
}

/// The days on which goods that left at one moment can have come back, in the business's calendar.
class StockReturnDays {
  const StockReturnDays({required this.first, required this.today, required this.at});

  /// The days after goods left at [leftAt].
  factory StockReturnDays.since(WidgetRef ref, DateTime leftAt) {
    final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
    final today = stockDayOf(ref, ref.read(clockProvider).now());
    return StockReturnDays(
      first: stockDayOf(ref, leftAt),
      today: today,
      at: (day) {
        if (!day.isBefore(today)) return null;
        // nobody asks the hour: noon stands for the day, and never before the goods had left
        final noon = businessAt(calendar, day.year, day.month, day.day, 12);
        return noon.isBefore(leftAt) ? leftAt : noon;
      },
    );
  }

  /// The day the goods left.
  final DateTime first;
  final DateTime today;

  /// The moment that is recorded for a day; null for today, which the server dates itself.
  final DateTime? Function(DateTime day) at;
}

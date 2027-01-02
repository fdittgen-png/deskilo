// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking sheet's "More options": the repeat (spec §5.2) and the date it runs until, available whenever the
// member books for themselves. #4746 -- apart from the sheet's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/time/workspace_time.dart';
import '../../../../../core/ui/dropdown_field.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../domain/booking_gate.dart';
import '../../../domain/reservation_repository.dart';
import '../booking_sheet_parts.dart';

/// The words of a repeat: "Does not repeat", "Every day", "Weekdays", "Every week".
String seriesPatternLabel(AppLocalizations l10n, SeriesPattern? pattern) => switch (pattern) {
      null => l10n.repeatNone,
      SeriesPattern.daily => l10n.repeatDaily,
      SeriesPattern.weekdays => l10n.repeatWeekdays,
      SeriesPattern.weekly => l10n.repeatWeekly,
    };

/// The last moment at which a repeat may begin a booking: on the day [until] stands on, at the time of day [start] begins.
/// A repeat runs until a day, that day included, while the series is made by comparing instants: a day taken as its
/// midnight would leave out the booking of that day, and so would the proposed day once the start was moved later.
DateTime seriesLastStart(DateTime until, DateTime start) {
  final day = WorkspaceTime.dateOf(until), time = WorkspaceTime.wall(start);
  // what a wall clock does not show of the start, its seconds, still counts when instants are compared
  final withinMinute = Duration(microseconds: start.microsecondsSinceEpoch % Duration.microsecondsPerMinute);
  return WorkspaceTime.at(day.year, day.month, day.day, time.hour, time.minute).add(withinMinute);
}

/// The repeat of a booking and the last day it runs to.
class BookingRepeatOptions extends StatelessWidget {
  const BookingRepeatOptions({
    super.key,
    required this.repeat,
    required this.first,
    required this.maxSeriesDays,
    required this.onChanged,
  });

  /// The repeat chosen (null: none) and the last day of the series.
  final ({SeriesPattern? pattern, DateTime until}) repeat;

  /// The first day of the series: the booking's.
  final DateTime first;

  /// The workspace's `max_series_days`; null (unread) is the server's default.
  final int? maxSeriesDays;
  final ValueChanged<({SeriesPattern? pattern, DateTime until})> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:pattern, :until) = repeat;
    return ExpansionTile(
      key: const ValueKey('booking-more-options'),
      tilePadding: EdgeInsets.zero,
      // #5232 — room for the Repeat field's floating label under the header.
      childrenPadding: bookingSectionPadding,
      initiallyExpanded: pattern != null,
      title: Text(l10n.bookingMoreOptions),
      children: [
        AppDropdownField<SeriesPattern?>(
          key: const ValueKey('booking-repeat'),
          label: l10n.planRepeatLabel,
          value: pattern,
          items: [for (final p in [null, ...SeriesPattern.values]) (p, seriesPatternLabel(l10n, p))],
          onChanged: (p) => onChanged((pattern: p, until: until)),
        ),
        if (pattern != null)
          BookingDateTile(
            label: l10n.planUntilDateLabel,
            value: until,
            first: first,
            lastDays: maxSeriesDays ?? seriesDaysWhenUnread,
            // a picked date is a day of the business, not a midnight of the device
            onPicked: (d) => onChanged((pattern: pattern, until: WorkspaceTime.at(d.year, d.month, d.day))),
          ),
      ],
    );
  }
}

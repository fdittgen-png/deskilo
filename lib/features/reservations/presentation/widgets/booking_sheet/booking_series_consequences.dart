// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5232 — what a repeat commits to, shown BEFORE the Reserve button: how many
// dates book and which, month by month, which would not book, and what
// each affected month uses. The dates come from the same
// server run the booking itself makes (`preview_series`, rolled back), so the
// conflicts, closures and the simultaneous-booking cap are the submission's
// own. Nothing is guessed: an unread preview or month says so.
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../domain/reservation_repository.dart';
import '../../../providers/booking_use_provider.dart';
import '../booking_use_lines.dart';

/// The repeat as the sheet holds it: the first window, the pattern and the
/// last day.
typedef SeriesDraft = ({
  DateTime start,
  DateTime end,
  SeriesPattern pattern,
  DateTime until,
});

/// Which dates of [SeriesDraft] would book, asked without writing anything.
typedef SeriesPreviewOf = Future<SeriesResult> Function(SeriesDraft draft);

/// The dates of [dates] by month (`yyyy-MM`), in time order, each the
/// calendar day [dateOf] reads it on.
Map<String, List<DateTime>> _byMonth(
  Iterable<DateTime> dates,
  DateTime Function(DateTime at) dateOf,
) {
  final days = [for (final d in dates) dateOf(d)]..sort();
  final byMonth = <String, List<DateTime>>{};
  for (final day in days) {
    final key = day.toIso8601String().substring(0, 7);
    (byMonth[key] ??= []).add(day);
  }
  return byMonth;
}

class BookingSeriesConsequences extends StatefulWidget {
  const BookingSeriesConsequences({
    super.key,
    required this.draft,
    required this.preview,
    required this.dateOf,
    this.memberId,
    this.seatId,
  });

  final SeriesDraft draft;
  final SeriesPreviewOf preview;

  /// The workspace's calendar day of an instant.
  final DateTime Function(DateTime at) dateOf;

  /// Whose months to say the use of; null where none can be read.
  final String? memberId;

  /// The seat or room of the repeat; null for a whole space.
  final String? seatId;

  @override
  State<BookingSeriesConsequences> createState() =>
      _BookingSeriesConsequencesState();
}

class _BookingSeriesConsequencesState extends State<BookingSeriesConsequences> {
  late Future<SeriesResult> _run = _ask();

  /// A previewer that cannot even be reached is an unread preview, not a
  /// broken sheet.
  Future<SeriesResult> _ask() => Future.sync(() => widget.preview(widget.draft));

  @override
  void didUpdateWidget(BookingSeriesConsequences old) {
    super.didUpdateWidget(old);
    // A new window, pattern or end asks again; a rebuild alone does not.
    if (old.draft != widget.draft) _run = _ask();
  }

  @override
  Widget build(BuildContext context) {
    final words = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      key: const ValueKey('booking-series-consequences'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: FutureBuilder<SeriesResult>(
        future: _run,
        builder: (context, snap) => switch (snap) {
          AsyncSnapshot(hasError: true) => Text(
            words.seriesPreviewUnavailable,
            key: const ValueKey('booking-series-unavailable'),
            style: small,
          ),
          AsyncSnapshot(:final data?) => _result(context, data),
          _ => Text(
            words.seriesPreviewLoading,
            key: const ValueKey('booking-series-checking'),
            style: small,
          ),
        },
      ),
    );
  }

  Widget _result(BuildContext context, SeriesResult run) {
    final words = context.l10n;
    final format = appFormatOf(context);
    final monthOf = format.dates(DateShape.monthYear);
    final dayOf = format.dates(DateShape.weekdayMonthDay);
    final booked = _byMonth(run.booked, widget.dateOf);
    final skipped = _byMonth(run.skipped, widget.dateOf).values.expand((d) => d);
    final memberId = widget.memberId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          words.seriesPreviewCount(run.booked.length),
          key: const ValueKey('booking-series-count'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final MapEntry(key: month, value: days) in booked.entries)
          Text(
            words.labelWithValue(
              monthOf.format(days.first),
              days.map(dayOf.format).join(', '),
            ),
            key: ValueKey('booking-series-month-$month'),
          ),
        if (skipped.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            words.seriesPreviewFailing,
            key: const ValueKey('booking-series-failing'),
          ),
          Text(skipped.map(dayOf.format).join(', ')),
        ],
        if (memberId != null && booked.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          BookingUseMonths(
            ask: BookingUseAsk(
              memberId: memberId,
              seatId: widget.seatId,
              windows: [
                for (final at in run.booked) (start: at, end: at.add(widget.draft.end.difference(widget.draft.start))),
              ],
            ),
            monthLabels: {
              for (final MapEntry(key: month, value: days) in booked.entries) month: monthOf.format(days.first),
            },
          ),
        ],
        Text(
          words.seriesPreviewAllowanceBasis,
          key: const ValueKey('booking-series-basis'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

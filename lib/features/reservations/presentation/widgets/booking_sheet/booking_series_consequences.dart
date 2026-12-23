// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5232 — what a repeat commits to, shown BEFORE the Reserve button: how many
// dates book and which, month by month, which would not book, and the
// allowance each affected month still has. The dates come from the same
// server run the booking itself makes (`preview_series`, rolled back), so the
// conflicts, closures and the simultaneous-booking cap are the submission's
// own. Nothing is guessed: an unread preview or allowance says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../money/providers/money_providers.dart';
import '../../../domain/reservation_repository.dart';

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
    this.allowanceMemberId,
  });

  final SeriesDraft draft;
  final SeriesPreviewOf preview;

  /// The workspace's calendar day of an instant.
  final DateTime Function(DateTime at) dateOf;

  /// Whose month allowances to show; null where none can be read.
  final String? allowanceMemberId;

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
    final memberId = widget.allowanceMemberId;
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
          for (final MapEntry(key: month, value: days) in booked.entries)
            _MonthAllowanceLine(
              memberId: memberId,
              period: month,
              monthLabel: monthOf.format(days.first),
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

/// The half-days still in one affected month's allowance, as the statement
/// read them; nothing while unread (the basis sentence stays).
class _MonthAllowanceLine extends ConsumerWidget {
  const _MonthAllowanceLine({
    required this.memberId,
    required this.period,
    required this.monthLabel,
  });

  final String memberId;
  final String period;
  final String monthLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(memberStatementProvider(memberId, period))) {
        AsyncData(value: final s?) when s.hasAllowance => Text(
          context.l10n.seriesPreviewMonthAllowance(
            monthLabel,
            s.remainingHalfDays,
          ),
          key: ValueKey('booking-series-allowance-$period'),
        ),
        _ => const SizedBox.shrink(),
      };
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar hub's plain selector, while calendarViews is off: the arrows, the day or range it shows (a tap
// picks another) and the day/range toggle. #4746 -- apart from the hub's state, which owns the dates.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';

class CalendarPlainSelector extends ConsumerWidget {
  const CalendarPlainSelector({
    super.key,
    required this.dates,
    required this.range,
    required this.onShift,
    required this.onPick,
    required this.onRange,
  });

  /// The day (from == to) or the range on screen.
  final ({DateTime from, DateTime to}) dates;
  final bool range;

  /// -1 or 1: one length of what is on screen back or forward.
  final ValueChanged<int> onShift;
  final VoidCallback onPick;
  final ValueChanged<bool> onRange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final (:from, :to) = dates;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(children: [
        IconButton(
          key: const ValueKey('calendar-prev'),
          tooltip: l10n.calendarPrevious,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onShift(-1),
        ),
        Expanded(
          child: TextButton(
            key: const ValueKey('calendar-date-button'),
            onPressed: onPick,
            child: Text(
              range && !from.isAtSameMomentAs(to)
                  ? '${format.shortDate(from)} – ${format.shortDate(to)}'
                  : format.date(from),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('calendar-next'),
          tooltip: l10n.calendarNext,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => onShift(1),
        ),
        SegmentedButton<bool>(
          key: const ValueKey('calendar-range-toggle'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.today_outlined),
              tooltip: l10n.calendarDay,
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.date_range_outlined),
              tooltip: l10n.calendarRange,
            ),
          ],
          selected: {range},
          onSelectionChanged: (s) => onRange(s.first),
        ),
      ]),
    );
  }
}

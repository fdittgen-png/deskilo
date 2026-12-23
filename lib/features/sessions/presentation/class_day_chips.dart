// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/edge_fade_scroll.dart';

/// The days of a list of classes as chips, each with how many classes it has, to show one day alone: the same chips
/// the booking page of a business shows. Nothing when the classes share one day.
class ClassDayChips extends StatelessWidget {
  const ClassDayChips({super.key, required this.days, required this.selected, required this.format, required this.onChanged,
      this.laterFrom, this.later = false, this.onLater});

  /// The day of every class, one entry per class.
  final List<DateTime> days;

  /// The day shown alone; null shows them all.
  final DateTime? selected;
  final AppFormat format;
  final ValueChanged<DateTime?> onChanged;

  /// From this day on the classes share one chip, "Later"; null gives every day its own.
  final DateTime? laterFrom;

  /// Whether "Later" is the chip chosen, and how it is chosen.
  final bool later;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final counts = <DateTime, int>{};
    for (final day in days) {
      counts.update(day, (n) => n + 1, ifAbsent: () => 1);
    }
    if (counts.length < 2) return const SizedBox.shrink();
    final from = laterFrom;
    bool isLater(DateTime day) => from != null && !day.isBefore(from);
    final laterCount = days.where(isLater).length;
    // a later day somebody came to on purpose keeps a chip of its own
    final shown = [for (final day in counts.keys) if (!isLater(day) || day == selected) day]..sort();
    return EdgeFadeScroll(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(children: [
        for (final day in <DateTime?>[null, ...shown])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
            child: ChoiceChip(
              key: ValueKey('class-date-$day'),
              showCheckmark: false,
              selected: !later && day == selected,
              label: Text(day == null ? context.l10n.calendarDeskAll : format.dates(DateShape.weekdayMonthDay).format(day)),
              avatar: CircleAvatar(child: Text('${counts[day] ?? days.length}')),
              onSelected: (choose) => onChanged(choose ? day : null),
            ),
          ),
        if (laterCount > 0)
          ChoiceChip(
            key: const ValueKey('class-date-later'),
            showCheckmark: false,
            selected: later,
            label: Text(context.l10n.sessionBookingLater),
            avatar: CircleAvatar(child: Text('$laterCount')),
            onSelected: (choose) => choose ? onLater?.call() : onChanged(null),
          ),
      ]),
    );
  }
}

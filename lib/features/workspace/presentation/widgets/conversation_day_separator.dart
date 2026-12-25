// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/calendar_days.dart';

/// Whether [a] and [b] fall on the same calendar day on the reader's wall
/// clock ([AppFormat.wall]: the workspace's or the device's, as they chose).
bool sameLocalDay(AppFormat format, DateTime a, DateTime b) =>
    calendarDaysBetween(format.wall(a), format.wall(b)) == 0;

/// #821 — "Today", "Yesterday" or the date, over the messages of that day; today's in the app's own colour, as in the
/// calendar. [day] and [today] are wall times.
class ConversationDaySeparator extends StatelessWidget {
  const ConversationDaySeparator({
    super.key,
    required this.day,
    required this.today,
  });

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, theme = Theme.of(context), ago = calendarDaysBetween(day, today);
    return Padding(
      key: ValueKey('conversation-day-${day.year}-${day.month}-${day.day}'),
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
      child: Semantics(
        header: true,
        child: Text(
          switch (ago) {
            0 => l10n.conversationToday,
            1 => l10n.conversationYesterday,
            _ => appFormatOf(context).dates(DateShape.weekdayDate).format(day),
          },
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            color: ago == 0 ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

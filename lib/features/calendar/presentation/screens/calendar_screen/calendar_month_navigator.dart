// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reservations calendar's month bar: previous, the month's name, next. #4746 -- apart from the screen.
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';

class CalendarMonthNavigator extends StatelessWidget {
  const CalendarMonthNavigator({super.key, required this.month, required this.onStep});

  final DateTime month;

  /// -1 or 1: one month back or forward.
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: AppSpacing.smH,
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('calendar-previous-month'),
            icon: const Icon(Icons.chevron_left),
            tooltip: l10n.calendarPreviousMonth,
            onPressed: () => onStep(-1),
          ),
          Expanded(
            child: Text(
              appFormatOf(context).dates(DateShape.monthYear).format(month),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            key: const ValueKey('calendar-next-month'),
            icon: const Icon(Icons.chevron_right),
            tooltip: l10n.calendarNextMonth,
            onPressed: () => onStep(1),
          ),
        ],
      ),
    );
  }
}

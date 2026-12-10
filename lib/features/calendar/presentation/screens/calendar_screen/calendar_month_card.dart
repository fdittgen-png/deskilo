// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reservations calendar's month on a soft rounded card; #611 -- a month slides in from the side it was asked
// from, the outgoing one leaves through the opposite edge. #4746 -- apart from the screen, which owns the month,
// the day and the clock.
import 'package:flutter/material.dart';

import '../../../../../core/motion/motion.dart';
import '../../../../../core/theme/app_elevation.dart';
import '../../../../../core/theme/app_radius.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/calendar/month_day_picker.dart';

class CalendarMonthCard extends StatelessWidget {
  const CalendarMonthCard({
    super.key,
    required this.slide,
    required this.selectedDay,
    required this.today,
    required this.days,
    required this.onSelect,
  });

  /// The month shown, its key, and the sense of the last navigation (+1 next, -1 previous).
  final ({DateTime month, String key, int delta}) slide;
  final DateTime selectedDay;

  /// The business's today.
  final DateTime today;

  /// The days marked: with my bookings, with other members'.
  final ({Set<DateTime> mine, Set<DateTime> others}) days;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final monthKey = ValueKey<String>('month-${slide.key}');
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.xs,
        AppSpacing.screenGutter,
        AppSpacing.sm,
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.xlAll,
        boxShadow: AppElevation.low(Theme.of(context).brightness),
      ),
      // The slide must not paint outside the rounded card (#611).
      clipBehavior: Clip.antiAlias,
      child: AnimatedSwitcher(
        duration: motionDuration(context, MotionTokens.emphasized),
        switchInCurve: MotionTokens.enter,
        switchOutCurve: MotionTokens.ease,
        transitionBuilder: (child, animation) {
          final incoming = child.key == monthKey;
          // The outgoing grid reverses toward its own begin offset, so mirroring it sends old and new the same way.
          final dx = (slide.delta >= 0 ? 0.25 : -0.25) * (incoming ? 1 : -1);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: Offset(dx, 0), end: Offset.zero).animate(animation),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(
          key: monthKey,
          child: MonthDayPicker(
            month: slide.month,
            selectedDay: selectedDay,
            today: today,
            myDays: days.mine,
            otherDays: days.others,
            onSelect: onSelect,
          ),
        ),
      ),
    );
  }
}

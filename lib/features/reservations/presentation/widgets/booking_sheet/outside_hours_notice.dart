// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/time/work_hours.dart';
import '../../../../../core/time/workspace_time.dart';
import '../../../../../core/ui/inline_banner.dart';
import '../../../../workspace/providers/workspace_providers.dart';

/// Says that the chosen time lies outside the opening hours and what it costs, before it is booked. Such a booking is
/// accepted; where the business refuses it, the refusal stands in the place of this. Nothing is shown for a time within
/// the hours.
class OutsideHoursNotice extends ConsumerWidget {
  const OutsideHoursNotice({super.key, required this.start, required this.end});

  /// The chosen window.
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = workDayWindow(WorkspaceTime.dateOf(start));
    if (!start.isBefore(open.start) && !end.isAfter(open.end)) return const SizedBox.shrink();
    final l10n = context.l10n, format = appFormatOf(context);
    final hours = WorkHours.current;
    // only a booking that touches no opening hour is spared; one that reaches into them is an ordinary booking
    final wholly = !end.isAfter(open.start) || !start.isBefore(open.end);
    final cost = switch (ref.watch(bookingPoliciesProvider).value?.outsideHoursMode) {
      null => null, // not read: what it costs is not guessed
      final mode when wholly && mode.isFree => l10n.bookingOutsideHoursFree,
      _ when wholly => l10n.bookingOutsideHoursUnlessBooked,
      _ => l10n.bookingOutsideHoursCounts,
    };
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: InlineBanner(
        key: const ValueKey('booking-outside-hours'),
        icon: Icons.schedule,
        severity: InlineBannerSeverity.info,
        text: [
          l10n.bookingOutsideHours(format.timeOfDay(hours.startMinutes), format.timeOfDay(hours.endMinutes)),
          ?cost,
        ].join(' '),
      ),
    );
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #574 — minute-grid workspaces get the SLIDER: the duration in the workspace's own steps, walk-up and punctual
// alike (a 10:00 arrival under a 5-minute grid slides to "until 12:00" in 5-minute ticks). #4746 -- apart from
// the booking sheet's state.
import 'package:flutter/material.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/l10n/lexicon.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../booking_range_text.dart';
import 'booking_sheet_rules.dart';

class BookingDurationSlider extends StatelessWidget {
  const BookingDurationSlider({
    super.key,
    required this.window,
    required this.step,
    required this.longest,
    required this.onEnd,
  });

  final ({DateTime start, DateTime end}) window;

  /// The grid step and the longest duration, in minutes.
  final int step;
  final int longest;

  /// The new end, one grid step at a time.
  final ValueChanged<DateTime> onEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:start, :end) = window;
    final range = bookingRangeText(context, appFormatOf(context), l10n, start, end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${lexiconText(context, key: 'planDurationLabel', fallback: l10n.planDurationLabel)} · $range',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        Slider(
          key: const ValueKey('booking-duration-slider'),
          value: end.difference(start).inMinutes.clamp(step, longest).toDouble(),
          min: step.toDouble(),
          max: longest.toDouble(),
          divisions: ((longest - step) ~/ step).clamp(1, 288),
          label: range,
          onChanged: (v) => onEnd(start.add(Duration(minutes: gridMinutesOf(v, step)))),
        ),
      ],
    );
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #818 -- the views' step bar: the arrows and the label of what is on screen ("Next 30 days · 2 Sep",
// "1 – 7 Sep", "September 2026"); the label opens a date picker that jumps the anchor. #4746 -- apart from the
// hub's state, which owns the selection and words the label.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';

class CalendarStepBar extends StatelessWidget {
  const CalendarStepBar({super.key, required this.label, required this.onStep, required this.onJump});

  /// What is on screen, as the hub words it in the workspace's calendar.
  final String label;

  /// -1 or 1: one view back or forward.
  final ValueChanged<int> onStep;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(children: [
      IconButton(
        key: const ValueKey('calendar-prev'),
        tooltip: l10n.calendarPrevious,
        icon: const Icon(Icons.chevron_left),
        onPressed: () => onStep(-1),
      ),
      Expanded(
        child: TextButton(
          key: const ValueKey('calendar-date-button'),
          onPressed: onJump,
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      ),
      IconButton(
        key: const ValueKey('calendar-next'),
        tooltip: l10n.calendarNext,
        icon: const Icon(Icons.chevron_right),
        onPressed: () => onStep(1),
      ),
    ]);
  }
}

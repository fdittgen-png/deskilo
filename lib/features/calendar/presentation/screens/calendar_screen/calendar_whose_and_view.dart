// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reservations calendar's two choices: whose bookings (mine or everyone's -- every member may see both, as
// the plan already shows the community's occupancy) and, #187, the selected day as a list or a timeline. #4746 --
// apart from the screen.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/view_toggle.dart';

class CalendarWhoseAndView extends StatelessWidget {
  const CalendarWhoseAndView({
    super.key,
    required this.everyone,
    required this.timeline,
    required this.onWhose,
    required this.onView,
  });

  final bool everyone;
  final bool timeline;

  /// True: everyone's bookings.
  final ValueChanged<bool> onWhose;

  /// True: the timeline.
  final ValueChanged<bool> onView;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: AppSpacing.lgH,
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(l10n.calendarMineTab)),
                ButtonSegment(value: true, label: Text(l10n.calendarEveryoneTab)),
              ],
              selected: {everyone},
              onSelectionChanged: (selection) => onWhose(selection.first),
            ),
          ),
          // #187: list vs. timeline for the selected-day area — the shared toggle idiom at full 48dp tap height
          // (#211).
          ViewToggle<bool>(
            key: const ValueKey('calendar-view-switch'),
            options: [
              ViewToggleOption(value: false, icon: Icons.view_list_outlined, tooltip: l10n.calendarListView),
              ViewToggleOption(value: true, icon: Icons.view_timeline_outlined, tooltip: l10n.calendarTimelineView),
            ],
            selected: timeline,
            onChanged: onView,
          ),
        ],
      ),
    );
  }
}

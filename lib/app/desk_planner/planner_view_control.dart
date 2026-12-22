// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../core/ui/calendar/calendar_view_bar.dart' show CalendarAlertsIcon;
import '../../features/events/presentation/widgets/calendar_decisions.dart' show pendingAlertCount;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView;
import 'desk_planner.dart';

/// Agenda lists the same business week as the resource grid.
DeskView plannerPeriod(PlannerView view) => switch (view) {
  PlannerView.day => DeskView.day,
  PlannerView.month => DeskView.month,
  PlannerView.week || PlannerView.agenda => DeskView.week,
};

/// Whether this business offers its alerts at all.
bool _alertsOffered(WidgetRef ref) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.eventsTab);

/// Whether the planner shows the alerts in place of its board: asked for by [address], and offered by the business.
bool plannerAlertsShown(WidgetRef ref, DeskPlannerAddress address) => address.alerts && _alertsOffered(ref);

/// The planner's views, with the business's alerts beside them: a button of its own where there is room, one more
/// entry of the control on a phone. Either carries the count of what waits for a decision.
class PlannerViewControl extends ConsumerWidget {
  const PlannerViewControl({
    super.key,
    required this.view,
    required this.onSelect,
    required this.alerts,
    required this.onAlerts,
  });

  /// The view on screen, or the one the alerts give way to.
  final PlannerView view;
  final ValueChanged<PlannerView> onSelect;

  /// Whether the alerts are shown in place of [view].
  final bool alerts;

  /// Called with true to show the alerts, with false to go back to [view].
  final ValueChanged<bool> onAlerts;

  /// Five entries side by side on a phone: narrow padding, full tap height.
  static const ButtonStyle _phoneEntries = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: AppSpacing.xs)),
    minimumSize: WidgetStatePropertyAll(Size.square(kMinInteractiveDimension)),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final views = [
      ButtonSegment(value: PlannerView.day, label: Text(l10n.calendarDay)),
      ButtonSegment(value: PlannerView.week, label: Text(l10n.calendarViewWeek)),
      ButtonSegment(value: PlannerView.month, label: Text(l10n.reserveMonthView)),
      ButtonSegment(value: PlannerView.agenda, label: Text(l10n.calendarViewAgenda)),
    ];
    final offered = _alertsOffered(ref);
    if (offered && !WindowClass.of(context).atLeast(WindowClass.medium)) {
      return SegmentedButton<PlannerView?>(
        key: const ValueKey('planner-view'),
        showSelectedIcon: false,
        style: _phoneEntries,
        // Null is the alerts, which are no view of the planner. An icon
        // alone: every entry gets the width of the widest.
        segments: [
          ...views,
          ButtonSegment(value: null, icon: _alertsIcon(ref, l10n.calendarViewAlerts), tooltip: l10n.calendarViewAlerts),
        ],
        selected: {if (alerts) null else view},
        onSelectionChanged: (chosen) => switch (chosen.first) {
          null => onAlerts(true),
          final view => onSelect(view),
        },
      );
    }
    final choice = SegmentedButton<PlannerView>(
      key: const ValueKey('planner-view'),
      showSelectedIcon: false,
      segments: views,
      // While the alerts are shown no view is: each of them can be tapped.
      emptySelectionAllowed: alerts,
      selected: {if (!alerts) view},
      onSelectionChanged: (views) => onSelect(views.first),
    );
    if (!offered) return choice;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: choice),
        const SizedBox(width: AppSpacing.md),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          emptySelectionAllowed: true,
          segments: [
            ButtonSegment(value: true, icon: _alertsIcon(ref, null), label: Text(l10n.calendarViewAlerts)),
          ],
          selected: {if (alerts) true},
          onSelectionChanged: (chosen) => onAlerts(chosen.isNotEmpty),
        ),
      ],
    );
  }

  /// The alerts' icon with their count; [name] says what it is where no label stands beside it.
  Widget _alertsIcon(WidgetRef ref, String? name) => CalendarAlertsIcon(
    key: const ValueKey('planner-alerts'),
    count: pendingAlertCount(ref),
    icon: Icon(Icons.notifications_outlined, semanticLabel: name),
  );
}

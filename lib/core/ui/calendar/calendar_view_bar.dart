// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import 'calendar_view.dart';

/// The calendar hub's view switcher and its Today button.
///
/// Extracted from the hub screen (#1183): it grew a `LayoutBuilder` so
/// the labels can give way sideways, and the screen it sat in was
/// already at its length budget.
class CalendarViewBar extends StatelessWidget {
  const CalendarViewBar({
    super.key,
    required this.view,
    required this.onView,
    required this.onToday,
    this.alertsAvailable = false,
    this.alertsSelected = false,
    this.onAlerts,
    this.alertsCount = 0,
  });

  final CalendarView view;
  final ValueChanged<CalendarView> onView;
  final VoidCallback onToday;

  /// The calendar is also where alerts and events live: a fourth view.
  final bool alertsAvailable;
  final bool alertsSelected;
  final VoidCallback? onAlerts;

  /// What waits for a decision — shown on the Alerts segment. #4017 — null
  /// when it could not be read: a mark without a number, named unknown.
  final int? alertsCount;

  static const _alerts = '__alerts__';

  /// #1183 — below this, the three view labels no longer fit side by
  /// side and the switcher shows icons alone. Measured from the widest
  /// of the five languages ("Wochenansicht" is the German week label),
  /// plus Material's own segment padding.
  static const double _labelWidth = 280;

  /// #4848 — an icon-only segment: the 48 dp target, no label padding.
  static const ButtonStyle _iconSegments = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: AppSpacing.xs)),
    minimumSize: WidgetStatePropertyAll(Size.square(kMinInteractiveDimension)),
  );

  /// Four segments (the Alerts view is offered) need more room.
  static const double _labelWidthFour = 400;

  /// The whole name of the view on screen.
  String _nameOf(AppLocalizations l10n) => alertsSelected
      ? l10n.calendarViewAlerts
      : switch (view) {
          CalendarView.agenda => l10n.calendarViewAgenda,
          CalendarView.week => l10n.calendarViewWeek,
          CalendarView.month => l10n.reserveMonthView,
        };

  // ── flag ON: the views ─────────────────────────────────────────────
  @override
    Widget build(BuildContext context) {
      final l10n = context.l10n;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm, AppSpacing.xs, AppSpacing.sm, 0),
        child: Row(children: [
          Expanded(
            // #1183 — sideways, the split layout gives this row about a
            // third of the width it has in portrait, and Material
            // answered by wrapping the labels MID-WORD: "Agen / da",
            // "Mont / h". Below the width the three labels need, the
            // switcher drops to icons and keeps its tooltips — the
            // labels were never the affordance, the icons are.
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Room for every label: show them all. Otherwise every
                // segment is its icon (with its tooltip) and the selected
                // view says its whole name beside the switch. #4848 — a
                // segmented button gives each segment the same width, so a
                // label in one segment alone was cut to "Ag…" at 390 px.
                final labelled = constraints.maxWidth >=
                    (alertsAvailable ? _labelWidthFour : _labelWidth);
                Widget? labelFor(Object value, String text) =>
                    labelled ? Text(text, maxLines: 1, overflow: TextOverflow.ellipsis) : null;
                // #3620 -- a segment with no label is still named: the icon
                // carries the view's name for the control's own node.
                Widget iconFor(Object value, IconData icon, String text) => Icon(
                      icon,
                      semanticLabel: labelFor(value, text) == null ? text : null,
                    );
                final switcher = SegmentedButton<Object>(
                  key: const ValueKey('calendar-view-switch'),
                  showSelectedIcon: false,
                  // Icons alone: each segment a 48 dp square; the name
                  // beside takes what is left of the row.
                  style: labelled ? null : _iconSegments,
                  segments: [
                    ButtonSegment(
                      value: CalendarView.agenda,
                      icon: iconFor(CalendarView.agenda, Icons.view_agenda_outlined, l10n.calendarViewAgenda),
                      label: labelFor(CalendarView.agenda, l10n.calendarViewAgenda),
                      tooltip: l10n.calendarViewAgenda,
                    ),
                    ButtonSegment(
                      value: CalendarView.week,
                      icon: iconFor(CalendarView.week, Icons.view_week_outlined, l10n.calendarViewWeek),
                      label: labelFor(CalendarView.week, l10n.calendarViewWeek),
                      tooltip: l10n.calendarViewWeek,
                    ),
                    ButtonSegment(
                      value: CalendarView.month,
                      icon: iconFor(CalendarView.month, Icons.calendar_month_outlined, l10n.reserveMonthView),
                      label: labelFor(CalendarView.month, l10n.reserveMonthView),
                      tooltip: l10n.reserveMonthView,
                    ),
                    if (alertsAvailable)
                      ButtonSegment(
                        value: _alerts,
                        icon: CalendarAlertsIcon(
                          count: alertsCount,
                          icon: iconFor(_alerts, Icons.notifications_outlined, l10n.calendarViewAlerts),
                        ),
                        label: labelFor(_alerts, l10n.calendarViewAlerts),
                        tooltip: l10n.calendarViewAlerts,
                      ),
                  ],
                  selected: {if (alertsSelected) _alerts else view},
                  onSelectionChanged: (s) {
                    final next = s.first;
                    if (next == _alerts) {
                      onAlerts?.call();
                    } else {
                      onView(next as CalendarView);
                    }
                  },
                );
                if (labelled) return switcher;
                // The icons keep their 48 dp each; the name beside gives
                // way first (a phone at 320 with large text left each
                // segment 46 wide when the icons took only the rest).
                // Material pads an icon segment to 64; held to one 48 dp
                // square each, the name has room beside them at 390.
                final segments = alertsAvailable ? 4 : 3;
                return Row(children: [
                  SizedBox(width: segments * kMinInteractiveDimension, child: switcher),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: ExcludeSemantics(
                      // The selected segment already names itself to a
                      // screen reader; this is its name for the eye.
                      child: Text(
                        _nameOf(l10n),
                        key: const ValueKey('calendar-view-name'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ),
          IconButton(
            key: const ValueKey('calendar-today'),
            tooltip: l10n.calendarToday,
            icon: const Icon(Icons.today_outlined),
            onPressed: onToday,
          ),
        ]),
    );
  }
}

/// #4021 — the alerts' icon, named with how many are new (#4056 — the
/// hub's view bar and the desk's view choice draw it alike). [count] is
/// null while it cannot be known.
class CalendarAlertsIcon extends StatelessWidget {
  const CalendarAlertsIcon({super.key, required this.count, required this.icon});

  final int? count;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (count) {
      null => Semantics(
        key: const ValueKey('calendar-alerts-unknown'),
        label: l10n.calendarAlertsCountUnknown,
        child: Badge(child: icon),
      ),
      final n when n > 0 => Semantics(
        key: const ValueKey('calendar-alerts-count'),
        label: l10n.calendarAlertsNew(n),
        child: Badge.count(count: n, child: icon),
      ),
      _ => icon,
    };
  }
}

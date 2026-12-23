// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner on a phone: opens on one day at the planner's address
// (`/calendar?board=sessions&day=…`). It reads the visible period only. A tap on a class
// opens the same form as at the desk (another hour, room or practitioner, another day of its week, or the date
// cancelled), which adds one change to the business's draft; the draft's count and Publish stand below the list. New
// classes, drags and copies stay at the desk.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/calendar/calendar_month_grid.dart';
import '../../core/ui/calendar/calendar_week_strip.dart';
import '../../core/ui/calendar/period_button.dart';
import '../../core/ui/edge_fade_scroll.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView, deskSpanOf, shiftDeskAnchor;
import '../resource_agenda/resource_agenda.dart';
import 'desk_planner.dart';
import 'desk_planner_draft.dart' show deskPlannerPublishKey;
import 'desk_planner_edits.dart';
import 'planner_overview.dart';
import 'planner_view_control.dart';

/// The address' view parameter: absent, the phone opens on one day.
const _viewParam = 'view';

class PlannerDayPage extends ConsumerWidget {
  const PlannerDayPage({required this.query, super.key});

  /// The address' query (`day`, `cols`, the alerts).
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (calendar == null || workspaceId == null) return const LoadingView();
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    final address = DeskPlannerAddress.parse(query, today: today);
    final view = query[_viewParam] == null ? PlannerView.day : address.view;
    final period = plannerPeriod(view);
    void go(DateTime day) => context.go(address.copyWith(day: day, view: view).location);
    final format = businessClockFormatOf(context);
    final day = address.day;
    final l10n = context.l10n;
    final alerts = plannerAlertsShown(ref, address);
    final choice = EdgeFadeScroll(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: PlannerViewControl(
        view: view,
        onSelect: (next) => context.go(address.copyWith(view: next).location),
        alerts: alerts,
        onAlerts: (shown) => context.go(address.copyWith(view: view, alerts: shown).location),
      ),
    );
    if (alerts) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            choice,
            const Expanded(child: InboxFace(key: ValueKey('calendar-alerts-view'))),
          ],
        ),
      );
    }
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          choice,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            child: Row(
              children: [
                ResourceAgenda(day, compact: true),
                IconButton(
                  key: const ValueKey('planner-day-prev'),
                  tooltip: l10n.calendarPrevious,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => go(shiftDeskAnchor(period, day, -1)),
                ),
                Expanded(
                  child: PeriodButton(
                    day: day,
                    onPick: go,
                    child: Text(
                      format.dates(period == DeskView.month ? DateShape.monthYear : DateShape.weekdayMonthDay).format(day),
                      key: const ValueKey('planner-day-label'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('planner-day-next'),
                  tooltip: l10n.calendarNext,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => go(shiftDeskAnchor(period, day, 1)),
                ),
                TextButton(
                  key: const ValueKey('planner-day-today'),
                  onPressed: () => go(today),
                  child: Text(l10n.calendarToday),
                ),
              ],
            ),
          ),
          Expanded(
            child: _Day(address: address.copyWith(view: view), calendar: calendar, workspaceId: workspaceId),
          ),
        ],
      ),
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({required this.address, required this.calendar, required this.workspaceId});

  final DeskPlannerAddress address;
  final WorkspaceCalendar calendar;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = address.day;
    final period = plannerPeriod(address.view);
    final span = deskSpanOf(period, day, weekStartOf(appFormatOf(context)));
    final key = (
      workspaceId: workspaceId,
      from: calendar.at(span.from.year, span.from.month, span.from.day),
      to: calendar.at(span.to.year, span.to.month, span.to.day),
    );
    final sessions = ref.watch(sessionPlanWeekProvider(key));
    final rooms = ref.watch(sessionRoomsProvider(workspaceId));
    final practitioners = ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider));
    return switch ((sessions, rooms, practitioners)) {
      (AsyncData(value: final sessions), AsyncData(value: final rooms), AsyncData(value: final practitioners)) => _list(
        context,
        ref,
        sessions,
        rooms,
        practitioners,
      ),
      (AsyncError(:final error), _, _) ||
      (_, AsyncError(:final error), _) ||
      (_, _, AsyncError(:final error)) => ReadFailureBanner(
        error: error,
        onRetry: () => ref
          ..invalidate(sessionPlanWeekProvider(key))
          ..invalidate(sessionRoomsProvider(workspaceId))
          ..invalidate(sessionPractitionersProvider(workspaceId)),
      ),
      _ => const LoadingView(),
    };
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    List<PlannedSession> sessions,
    List<SessionRoom> rooms,
    List<SessionPractitioner> practitioners,
  ) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final entries = ref.watch(sessionTimetableProvider(workspaceId));
    final draft = ref.watch(sessionPlanDraftProvider(workspaceId)).value;
    final services = ref.watch(allServicesProvider).value ?? const <ServiceItem>[]; // empty-ok: a name shows once read
    final byId = {for (final e in entries.value ?? const <TimetableEntry>[]) e.id: e}; // empty-ok: read only until read
    final week = deskSpanOf(DeskView.week, address.day, weekStartOf(format));
    final editor = PlannerEditor(
      context: context,
      ref: ref,
      workspaceId: workspaceId,
      week: (
        days: [for (var d = week.from; d.isBefore(week.to); d = DateTime(d.year, d.month, d.day + 1)) d],
        rooms: rooms,
        practitioners: practitioners,
        source: address.columns,
        minuteOf: (at) => calendar.wall(at).hour * Duration.minutesPerHour + calendar.wall(at).minute,
        dateOf: calendar.dateOf,
      ),
      entries: byId,
    );
    final roomNames = {for (final r in rooms) r.id: r.name};
    final practitionerNames = {for (final p in practitioners) p.id: p.displayName};
    if (address.view != PlannerView.day) {
      return _overview(context, ref, sessions, week.from, (s) => [
            if (s.roomId == null) l10n.sessionPlannerOnline else ?roomNames[s.roomId],
            ?practitionerNames[s.practitionerId],
          ].join(' · '));
    }
    final ordered = [...sessions]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final changes = draft?.changes.length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
                  children: [
                    // the rooms held that day above its classes: a class is not planned over one
                    RoomReserveButton(workspaceId: workspaceId, day: address.day),
                    SessionRoomHolds(workspaceId: workspaceId, day: address.day, weekStart: week.from),
                    if (ordered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          l10n.sessionPlannerDayEmpty,
                          key: const ValueKey('planner-day-empty'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final s in ordered)
                      _tile(context, s, (
                        room: s.roomId == null ? l10n.sessionPlannerOnline : roomNames[s.roomId] ?? '',
                        practitioner: practitionerNames[s.practitionerId] ?? '',
                        onTap: entries.hasValue && s.entryId != null && s.state == PlannedSessionState.scheduled
                            ? () => editor.actions.onSessionTap(s)
                            : null,
                      )),
                  ],
                ),
        ),
        if (draft case final d? when changes > 0)
          _publishBar(
            context,
            changes,
            () => PlannerEdits.publish(
              context,
              ref,
              workspaceId,
              d,
              PlanChangeWords(
                l10n: l10n,
                format: format,
                services: {for (final s in services) s.id: s.name},
                entries: byId,
              ),
            ),
          ),
      ],
    );
  }

  /// The week and month views: the days with classes marked, a tap opens that day.
  Widget _overview(
    BuildContext context,
    WidgetRef ref,
    List<PlannedSession> sessions,
    DateTime weekStart,
    String Function(PlannedSession) details,
  ) {
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    void open(DateTime day) => context.go(address.copyWith(view: PlannerView.day, day: day).location);
    final counts = <DateTime, int>{};
    for (final s in sessions.where((s) => !s.state.isOff)) {
      counts.update(calendar.dateOf(s.startsAt), (n) => n + 1, ifAbsent: () => 1);
    }
    final markers = {for (final day in counts.keys) day: {CalendarKind.session.group}};
    if (address.view == PlannerView.month) {
      return SingleChildScrollView(
        child: CalendarMonthGrid(
          month: address.day,
          selectedDay: address.day,
          today: today,
          groupsByDay: markers,
          onSelect: open,
        ),
      );
    }
    return Column(children: [
      if (address.view == PlannerView.week)
        CalendarWeekStrip(
          weekStart: weekStart,
          selectedDay: address.day,
          today: today,
          groupsByDay: markers,
          countsByDay: counts,
          onSelect: open,
        ),
      Expanded(
        child: PlannerOverview(
          month: false,
          anchor: address.day,
          today: today,
          sessions: sessions,
          dayOf: calendar.dateOf,
          open: open,
          details: details,
        ),
      ),
    ]);
  }

  /// The draft's count of changes and its Publish, below the day's list.
  Widget _publishBar(BuildContext context, int changes, VoidCallback onPublish) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Text(l10n.sessionPlannerDraftCount(changes), key: const ValueKey('planner-draft-count')),
          ),
          FilledButton(
            key: deskPlannerPublishKey,
            onPressed: onPublish,
            child: Text(l10n.sessionPlannerPublish),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, PlannedSession s, _TileFacts facts) {
    final format = businessClockFormatOf(context);
    final wall = calendar.wall(s.startsAt);
    final cancelled = s.state == PlannedSessionState.cancelled;
    return ListTile(
      key: ValueKey('planner-day-session-${s.id}'),
      leading: Text(format.wallTime(wall)),
      title: Text(s.serviceName),
      subtitle: Text([facts.room, facts.practitioner].where((w) => w.isNotEmpty).join(' · ')),
      trailing: cancelled ? Text(context.l10n.sessionPlannerCancelled) : null,
      enabled: !cancelled,
      onTap: facts.onTap,
    );
  }
}

/// What a session's line says beside its own facts, and what a tap on it does (null: read only).
typedef _TileFacts = ({String room, String practitioner, VoidCallback? onTap});

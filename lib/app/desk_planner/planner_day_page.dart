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

import '../../core/cache/read_failure.dart';
import '../../core/calendar/calendar_item.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/kept_unless_refused.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/calendar/calendar_month_grid.dart';
import '../../core/ui/calendar/calendar_week_strip.dart';
import '../../core/ui/calendar/period_button.dart';
import '../../core/ui/edge_fade_scroll.dart';
import '../../core/ui/kit/skeleton.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/session_leader_words.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskSpan, DeskView, deskSpanOf, shiftDeskAnchor;
import '../resource_agenda/resource_agenda.dart';
import 'desk_planner.dart';
import 'desk_planner_draft.dart' show deskPlannerPublishKey;
import 'desk_planner_edits.dart';
import 'planner_overview.dart';
import 'planner_reads.dart';
import 'planner_view_control.dart';

/// The address' view parameter: absent, the phone opens on one day.
const _viewParam = 'view';

class PlannerDayPage extends ConsumerWidget {
  const PlannerDayPage({required this.query, super.key});

  /// The address' query (`day`, `cols`, the alerts).
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final calendar = plannerCalendarOf(ref, workspaceId);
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

/// The period the address names: one day as a list, or the week, the month and the agenda with a day to open.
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
    final sessions = keptUnlessRefused(ref.watch(sessionPlanWeekProvider(key)));
    final rooms = keptUnlessRefused(ref.watch(sessionRoomsProvider(workspaceId)));
    final practitioners = ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final read = (sessions: sessions, rooms: rooms, practitioners: practitioners);
    final reads = <PlannerRead>[
      (value: sessions, again: () => ref.invalidate(sessionPlanWeekProvider(key))),
      (value: rooms, again: () => ref.invalidate(sessionRoomsProvider(workspaceId))),
      (value: practitioners, again: () => ref.invalidate(sessionPractitionersProvider(workspaceId))),
    ];
    if (address.view == PlannerView.day) return _list(context, ref, read, reads);
    final names = _namesOf(read);
    final online = context.l10n.sessionPlannerOnline;
    return PlannerReadFrame(
      reads: reads,
      child: _overview(context, ref, sessions, span, (s) => [
            if (s.roomId == null) online else ?names.rooms[s.roomId],
            if (s.leaderNamesIn(names.practitioners) case final who when who.isNotEmpty) leaderNamesJoined(context.l10n, who),
          ].join(' · ')),
    );
  }

  /// The rooms' and the practitioners' names by id, as far as they are read.
  ({Map<String, String> rooms, Map<String, String> practitioners}) _namesOf(_DayRead read) => (
    rooms: {for (final r in read.rooms.value ?? const <SessionRoom>[]) r.id: r.name}, // empty-ok: a name shows once read
    practitioners: {
      for (final p in read.practitioners.value ?? const <SessionPractitioner>[]) p.id: p.displayName, // empty-ok: as above
    },
  );

  /// The classes of the day, with the draft's count and Publish below them.
  Widget _list(BuildContext context, WidgetRef ref, _DayRead read, List<PlannerRead> reads) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final entries = keptUnlessRefused(ref.watch(sessionTimetableProvider(workspaceId)));
    final drafted = keptUnlessRefused(ref.watch(sessionPlanDraftProvider(workspaceId)));
    final draft = drafted.value;
    final services = keptUnlessRefused(ref.watch(allServicesProvider)).value ?? const <ServiceItem>[]; // empty-ok: a name shows once read
    final byId = {for (final e in entries.value ?? const <TimetableEntry>[]) e.id: e}; // empty-ok: read only until read
    final week = deskSpanOf(DeskView.week, address.day, weekStartOf(format));
    final heldWeek = roomHoldWeek(workspaceId, week.from);
    final holds = ref.watch(sessionRoomHoldsProvider(heldWeek)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    // The holds say their own failure where they stand. Here they count as something still being read, and as a refusal:
    // their part would keep the rooms of before on the page.
    final holdsAside = !holds.hasValue && (firstRead(holds) || classifyReadFailure(holds.error!) == ReadFailure.denied);
    // a tap opens the class on its room, its practitioner and its line in the timetable: all of them are read first
    final ready = read.rooms.hasValue && read.practitioners.hasValue && entries.hasValue;
    final editor = !ready
        ? null
        : PlannerEditor(
      context: context,
      ref: ref,
      workspaceId: workspaceId,
      week: (
        days: [for (var d = week.from; d.isBefore(week.to); d = DateTime(d.year, d.month, d.day + 1)) d],
        rooms: read.rooms.requireValue,
        practitioners: read.practitioners.requireValue,
        source: address.columns,
        minuteOf: (at) => calendar.wall(at).hour * Duration.minutesPerHour + calendar.wall(at).minute,
        dateOf: calendar.dateOf,
      ),
      entries: byId,
    );
    final names = _namesOf(read);
    final ordered = [...?read.sessions.value]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final changes = draft?.changes.length ?? 0;
    final frame = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
                  children: [
                    // the rooms held that day above its classes: a class is not planned over one
                    RoomReserveButton(workspaceId: workspaceId, day: address.day),
                    // while they are read for the first time the line above says so; a spinner here would push the classes
                    if (!holdsAside)
                      SessionRoomHolds(workspaceId: workspaceId, day: address.day, weekStart: week.from),
                    ..._insteadOfClasses(context, read.sessions),
                    for (final s in ordered)
                      _tile(context, s, (
                        room: s.roomId == null ? l10n.sessionPlannerOnline : names.rooms[s.roomId] ?? '',
                        practitioner: leaderNamesJoined(l10n, s.leaderNamesIn(names.practitioners)),
                        onTap: editor != null && s.entryId != null && s.state == PlannedSessionState.scheduled
                            ? () => editor.actions.onSessionTap(s)
                            : null,
                      )),
                  ],
                ),
        ),
        if (draft case final d? when changes > 0 && entries.hasValue)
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
    return PlannerReadFrame(
      reads: [
        ...reads,
        (value: entries, again: () => ref.invalidate(sessionTimetableProvider(workspaceId))),
        (value: drafted, again: () => ref.invalidate(sessionPlanDraftProvider(workspaceId))),
        if (holdsAside) (value: holds, again: () => ref.invalidate(sessionRoomHoldsProvider(heldWeek))),
      ],
      child: frame,
    );
  }

  /// What stands where the classes will: their places while they are read, the word that there is none once they are.
  List<Widget> _insteadOfClasses(BuildContext context, AsyncValue<List<PlannedSession>> sessions) => [
    if (firstRead(sessions))
      for (var i = 0; i < 3; i++) _waitingTile(context, i),
    if (sessions.value?.isEmpty ?? false)
      Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          context.l10n.sessionPlannerDayEmpty,
          key: const ValueKey('planner-day-empty'),
          textAlign: TextAlign.center,
        ),
      ),
  ];

  /// The place of a class while the day is read: a line as high as [_tile], with nothing to press.
  Widget _waitingTile(BuildContext context, int index) {
    final theme = Theme.of(context);
    return ListTile(
      key: ValueKey('planner-day-waiting-$index'),
      leading: const SkeletonLine(width: SkeletonLine.shortWidth),
      title: const Align(alignment: AlignmentDirectional.centerStart, child: SkeletonLine()),
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SkeletonLine(style: theme.textTheme.bodyMedium),
      ),
    );
  }

  /// The week and month views: the days with classes marked, a tap opens that day.
  Widget _overview(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<PlannedSession>> read,
    DeskSpan span,
    String Function(PlannedSession) details,
  ) {
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    void open(DateTime day) => context.go(address.copyWith(view: PlannerView.day, day: day).location);
    final counts = <DateTime, int>{};
    final sessions = read.value;
    for (final s in (sessions ?? const <PlannedSession>[]).where((s) => !s.state.isOff)) {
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
          weekStart: span.from,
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
          days: [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d],
          sessions: sessions,
          waiting: firstRead(read),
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

/// What the page reads of its period: the classes, the rooms and the practitioners.
typedef _DayRead = ({
  AsyncValue<List<PlannedSession>> sessions,
  AsyncValue<List<SessionRoom>> rooms,
  AsyncValue<List<SessionPractitioner>> practitioners,
});

/// What a session's line says beside its own facts, and what a tap on it does (null: read only).
typedef _TileFacts = ({String room, String practitioner, VoidCallback? onTap});

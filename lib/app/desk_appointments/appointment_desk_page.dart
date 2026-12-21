// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The appointments at the desk: the day or the week with one column per practitioner the caller may book with, the
// hours down, the appointments drawn where they fall. An appointment tapped opens beside the grid; a practitioner's free
// time tapped opens "book for a client" in the panel, on that practitioner, day and time. The free times and every rule
// are the server's: the panel offers the free times it computes, and books through the one command a phone uses. On a
// phone (below a large window) the way to book for a client stays the page it was.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/text/collation.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/day_axis.dart';
import '../../core/time/work_hours.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/loading_view.dart';
import '../../features/sessions/domain/appointment_reassign.dart';
import '../../features/sessions/domain/appointments.dart';
import '../../features/sessions/domain/session_booking.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/appointment_booking_screen.dart';
import '../../features/sessions/presentation/appointment_picker.dart' show AppointmentDeskStart;
import '../../features/sessions/presentation/appointment_reassign_sheet.dart';
import '../../features/sessions/providers/session_booking_providers.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView, deskSpanOf, shiftDeskAnchor;
import '../desk_planner/desk_planner_grid.dart';
import 'appointment_desk_panes.dart';

/// The page that books an appointment for a client, in the window's posture: the grid of appointments with its panel at
/// the desk, the booking page on a phone.
class AppointmentForClientPage extends StatelessWidget {
  const AppointmentForClientPage({super.key});

  @override
  Widget build(BuildContext context) => WindowClass.of(context).atLeast(WindowClass.large)
      ? const AppointmentDeskPage()
      : const AppointmentBookingScreen(forClient: true);
}

/// The appointments by practitioner at the desk, with the panel beside them.
class AppointmentDeskPage extends ConsumerStatefulWidget {
  const AppointmentDeskPage({super.key});

  @override
  ConsumerState<AppointmentDeskPage> createState() => _AppointmentDeskPageState();
}

class _AppointmentDeskPageState extends ConsumerState<AppointmentDeskPage> {
  /// The day the period is anchored on; null: today on the business's calendar.
  DateTime? _anchor;
  DeskView _view = DeskView.week;

  /// What the panel holds: an appointment booked from a free time, or one appointment opened; neither, no panel.
  AppointmentDeskStart? _booking;
  BookableSession? _opened;

  /// Each tap opens the panel afresh, so the picker starts again on what was tapped.
  int _opening = 0;

  /// Shows [booking] or [opened] in the panel; neither closes it. A booking starts the picker afresh.
  void _panel({AppointmentDeskStart? booking, BookableSession? opened}) => setState(() {
    if (booking != null) _opening++;
    _booking = booking;
    _opened = opened;
  });

  void _book({String? practitionerId, required DateTime day, DateTime? at}) => _panel(
    booking: AppointmentDeskStart(practitionerId: practitionerId, day: day, at: at, onBooked: _close),
  );

  void _close() => _panel();

  /// Hands [session] to another practitioner; once it is done the panel closes, the grid drawing it anew.
  Future<void> _reassign(String workspaceId, BookableSession session, List<AppointmentService> services) async {
    final done = await AppointmentReassignSheet.open(
      context,
      ref,
      workspaceId: workspaceId,
      session: session,
      services: services,
    );
    if (done && mounted) _close();
  }

  /// Shows the period of [day] and in [view]; what is not given stays.
  void _show({DateTime? day, DeskView? view}) => setState(() {
    _anchor = day ?? _anchor;
    _view = view ?? _view;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.appointmentForClientAction,
        actions: [HelpDot(l10n.appointmentForClientAction, anchor: HelpAnchor.sessionBookForClient)],
      ),
      body: workspaceId == null || calendar == null
          ? const LoadingView()
          : AsyncReadBody(
              value: ref.watch(bookForClientOptionsProvider(workspaceId)),
              onRetry: () => ref.invalidate(bookForClientOptionsProvider(workspaceId)),
              data: (services) => services.isEmpty
                  ? Center(
                      child: Text(l10n.appointmentForClientNoServices, key: const ValueKey('appointment-no-services')),
                    )
                  : _body(context, workspaceId, calendar, services),
            ),
    );
  }

  Widget _body(BuildContext context, String workspaceId, WorkspaceCalendar calendar, List<AppointmentService> services) {
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    final anchor = _anchor ?? today;
    final span = deskSpanOf(_view, anchor, weekStartOf(ref.watch(appFormatProvider)));
    final days = [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d];
    final key = (
      workspaceId: workspaceId,
      from: calendar.at(span.from.year, span.from.month, span.from.day),
      to: calendar.at(span.to.year, span.to.month, span.to.day),
    );
    final practitioners = _practitionersOf(services);
    final panel = switch ((_booking, _opened)) {
      (final start?, _) => AppointmentDeskPanel(
        title: context.l10n.appointmentForClientAction,
        onClose: _close,
        child: AppointmentDeskBooking(
          key: ValueKey('appointment-desk-booking-$_opening'),
          workspaceId: workspaceId,
          services: services,
          start: start,
        ),
      ),
      (_, final session?) => AppointmentDeskPanel(
        title: context.l10n.lexiconWordAppointment,
        onClose: _close,
        child: AppointmentDeskDetail(
          session: session,
          practitioner: practitioners[session.practitionerId] ?? '',
          rosterShown: ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewRoster),
          // an appointment still to come, by whoever books for any practitioner
          onReassign:
              mayReassignAppointments(ref.watch(myPermissionsProvider)) &&
                  session.startsAt.isAfter(ref.watch(clockProvider).now())
              ? () => _reassign(workspaceId, session, services)
              : null,
        ),
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, anchor, today, days),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AsyncReadBody(
                  value: ref.watch(appointmentSessionsProvider(key)),
                  onRetry: () => ref.invalidate(appointmentSessionsProvider(key)),
                  data: (sessions) => _grid(context, calendar, days, practitioners, sessions),
                ),
              ),
              ?panel,
            ],
          ),
        ),
      ],
    );
  }

  /// The practitioners the caller may book with, by id, in the order of their names: the grid's columns.
  static Map<String, String> _practitionersOf(List<AppointmentService> services) {
    final names = <String, String>{
      for (final s in services)
        for (final p in s.practitioners) p.id: p.name,
    };
    final ids = names.keys.toList()..sort((a, b) => compareNames(names[a]!, names[b]!));
    return {for (final id in ids) id: names[id]!};
  }

  Widget _header(BuildContext context, DateTime anchor, DateTime today, List<DateTime> days) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    void go(DateTime day) => _show(day: day);
    final label = _view == DeskView.day
        ? format.dates(DateShape.weekdayMonthDay).format(anchor)
        : '${format.dates(DateShape.monthDay).format(days.first)} – ${format.dates(DateShape.monthDay).format(days.last)}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IconButton(
            key: const ValueKey('appointment-desk-prev'),
            tooltip: l10n.calendarPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => go(shiftDeskAnchor(_view, anchor, -1)),
          ),
          Text(label, key: const ValueKey('appointment-desk-period'), style: Theme.of(context).textTheme.titleMedium),
          IconButton(
            key: const ValueKey('appointment-desk-next'),
            tooltip: l10n.calendarNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => go(shiftDeskAnchor(_view, anchor, 1)),
          ),
          TextButton(
            key: const ValueKey('appointment-desk-today'),
            onPressed: () => go(today),
            child: Text(l10n.calendarToday),
          ),
          SegmentedButton<DeskView>(
            key: const ValueKey('appointment-desk-view'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: DeskView.day, label: Text(l10n.calendarDay)),
              ButtonSegment(value: DeskView.week, label: Text(l10n.calendarViewWeek)),
            ],
            selected: {_view},
            onSelectionChanged: (s) => _show(view: s.first),
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('appointment-desk-book'),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: Text(l10n.appointmentForClientAction),
            onPressed: () => _book(day: anchor),
          ),
        ],
      ),
    );
  }

  Widget _grid(
    BuildContext context,
    WorkspaceCalendar calendar,
    List<DateTime> days,
    Map<String, String> practitioners,
    List<BookableSession> sessions,
  ) {
    // only the appointments of the practitioners shown: a practitioner who books their own sees their own column
    final shown = [for (final s in sessions) if (practitioners.containsKey(s.practitionerId)) s];
    final byId = {for (final s in shown) s.id: s};
    final planned = [for (final s in shown) _plannedOf(s)];
    // the default hours draw the day until the business's own are read; the axis widens to hold every appointment
    final hours = ref.watch(workHoursProvider).value ?? WorkHours.defaults; // empty-ok: default hours, not an empty list
    final online = context.l10n.sessionPlannerOnline;
    final grid = DeskPlannerGrid(
      days: days,
      axes: _axes(calendar, days, planned, hours),
      columns: [for (final e in practitioners.entries) PlanColumn(id: e.key, name: e.value)],
      source: PlanColumnSource.practitioners,
      sessions: planned,
      dayOf: calendar.dateOf,
      focusDay: _view == DeskView.day ? days.first : null,
      onDay: (day) => _show(day: day, view: DeskView.day),
      otherName: (s) => switch (byId[s.id]?.roomName) {
        null || '' => online,
        final room => room,
      },
      actions: PlannerActions(
        onFreeTap: (day, column, at) => _book(practitionerId: column.id, day: day, at: at),
        onSessionTap: (s) {
          if (byId[s.id] case final session?) _panel(opened: session);
        },
      ),
    );
    if (shown.isNotEmpty) return grid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(context.l10n.appointmentDeskEmpty, key: const ValueKey('appointment-desk-empty')),
        ),
        Expanded(child: grid),
      ],
    );
  }

  /// An appointment drawn as the planner draws a session: in its practitioner's column, from its start to its end.
  static PlannedSession _plannedOf(BookableSession s) => PlannedSession(
    id: s.id,
    serviceId: s.serviceId,
    serviceName: s.serviceName,
    practitionerId: s.practitionerId,
    startsAt: s.startsAt,
    endsAt: s.endsAt,
    capacity: s.capacity,
    booked: s.taken,
  );

  /// Each day's axis over the open hours, widened to the whole hours that hold every appointment shown, so one outside
  /// them is drawn rather than dropped.
  static List<DayAxis> _axes(WorkspaceCalendar calendar, List<DateTime> days, List<PlannedSession> sessions, WorkHours hours) {
    var start = hours.startMinutes;
    var end = hours.endMinutes;
    for (final s in sessions) {
      final from = calendar.wall(s.startsAt).hour * Duration.minutesPerHour;
      final to = calendar.dateOf(s.endsAt) == calendar.dateOf(s.startsAt)
          ? (calendar.wall(s.endsAt).hour + 1) * Duration.minutesPerHour
          : Duration.minutesPerDay;
      if (from < start) start = from;
      if (to > end) end = to;
    }
    return [
      for (final d in days)
        buildDayAxis(
          calendar.location,
          d,
          startMinutes: start,
          endMinutes: end > Duration.minutesPerDay ? Duration.minutesPerDay : end,
        ),
    ];
  }
}

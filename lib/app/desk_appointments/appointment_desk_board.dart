// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The appointments at the desk: a row for each practitioner the caller may book with, the appointments where they fall.
// One tapped opens beside the board, one carried to another row goes to that practitioner; a free time tapped opens "book
// for a client" in the panel, on that practitioner, day and time. The free times and every rule are the server's: the
// panel offers the times it computes and books through the one command a phone uses.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/text/collation.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/ui/board/app_board.dart';
import '../../core/ui/board/board_ask.dart';
import '../../core/ui/board/board_file.dart';
import '../../core/ui/board/board_preferences.dart' show CalendarColour;
import '../../core/ui/board/board_tools.dart';
import '../../core/ui/board/board_zones.dart';
import '../../features/sessions/domain/appointment_reassign.dart';
import '../../features/sessions/domain/appointments.dart';
import '../../features/sessions/domain/class_calendar_file.dart' show classUid;
import '../../features/sessions/domain/session_booking.dart';
import '../../features/sessions/domain/session_resources.dart' show PractitionerTimes;
import '../../features/sessions/presentation/appointment_picker.dart' show AppointmentDeskStart;
import '../../features/sessions/presentation/appointment_reassign_sheet.dart';
import '../../features/sessions/presentation/class_rows.dart' show teacherHours;
import '../../features/sessions/providers/session_booking_providers.dart';
import '../../features/sessions/providers/session_resource_providers.dart' show practitionerTimesProvider;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'appointment_desk_panes.dart';

/// The appointments of [services] by practitioner at the desk, with the panel beside them.
class AppointmentDeskBoard extends ConsumerStatefulWidget {
  const AppointmentDeskBoard({
    required this.workspaceId,
    required this.board,
    required this.services,
    this.first,
    this.aside,
    super.key,
  });

  final String workspaceId;
  final BusinessBoard board;

  /// What the caller may book for a client.
  final List<AppointmentService> services;

  /// Opens with the panel that books this service, on today; null opens without it.
  final AppointmentService? first;

  /// What stands beside the board while no panel does, given the way to book a service there; null for nothing.
  final Widget Function(BuildContext context, ValueChanged<AppointmentService> book)? aside;

  @override
  ConsumerState<AppointmentDeskBoard> createState() => _AppointmentDeskBoardState();
}

class _AppointmentDeskBoardState extends ConsumerState<AppointmentDeskBoard> {
  /// Starts on today, by practitioner.
  late final _board = BoardController(
    anchor: widget.board.zone.wallOf(ref.read(clockProvider).now()).day,
    form: BoardForm.resources,
    firstWeekday: widget.board.options.firstWeekday,
  )..addListener(() => setState(() {}));
  late final _editing = BoardEditing<BookableSession>(
    apply: _apply,
    rules: [withinRights, notInThePast, _givesService, oneAtATime],
  );

  /// What the panel holds: an appointment booked from a free time, or one appointment opened; neither, no panel.
  AppointmentDeskStart? _booking;
  BookableSession? _opened;

  /// The service the panel starts on; null: the first one the practitioner tapped gives.
  late AppointmentService? _first = widget.first;

  /// Each tap opens the panel afresh, so the picker starts again on what was tapped.
  int _opening = 0;

  @override
  void initState() {
    super.initState();
    if (widget.first != null) _booking = AppointmentDeskStart(day: _board.anchor.date, onBooked: _booked);
  }

  @override
  void dispose() {
    _board.dispose();
    _editing.dispose();
    super.dispose();
  }

  /// Shows [booking] or [opened] in the panel; neither closes it.
  void _panel({AppointmentDeskStart? booking, BookableSession? opened, AppointmentService? first}) => setState(() {
    if (booking != null) _opening++;
    _first = first;
    _booking = booking;
    _opened = opened;
  });

  void _close() => _panel();

  /// An appointment was booked that starts at [startsAt]: the panel closes and the board shows its day.
  void _booked(DateTime startsAt) {
    _close();
    _board.goTo(widget.board.zone.wallOf(startsAt).day);
  }

  /// Opens the panel that books, on [day] or the one the board shows.
  void _book({DateTime? day, String? practitionerId, DateTime? at, AppointmentService? first}) => _panel(
    booking: AppointmentDeskStart(
      practitionerId: practitionerId,
      day: day ?? _board.anchor.date,
      at: at,
      onBooked: _booked,
    ),
    first: first,
  );

  /// The practitioners the caller may book with, by id, in the order of their names: the rows.
  Map<String, String> get _practitioners {
    final names = <String, String>{
      for (final service in widget.services)
        for (final practitioner in service.practitioners) practitioner.id: practitioner.name,
    };
    final ids = names.keys.toList()..sort((a, b) => compareNames(names[a]!, names[b]!));
    return {for (final id in ids) id: names[id]!};
  }

  @override
  Widget build(BuildContext context) {
    final AppointmentDeskBoard(:workspaceId, :board) = widget;
    final l10n = context.l10n, practitioners = _practitioners, features = ref.watch(enabledFeaturesSyncProvider);
    final key = (
      workspaceId: workspaceId,
      from: board.zone.instantOf(_board.weeks.first, 0),
      to: board.zone.instantOf(_board.weeks.last + 1, 0),
    );
    final read = ref.watch(appointmentSessionsProvider(key)), times = ref.watch(practitionerTimesProvider(workspaceId));
    final worked = _worked(times.value, practitioners.keys), lost = times.hasError && !times.hasValue;
    final items = switch (read.value) {
      null => null,
      final sessions => [
        for (final session in sessions)
          // a practitioner who books their own sees their own row
          if (practitioners.containsKey(session.practitionerId)) _itemOf(session, practitioners),
      ],
    };
    final none = items != null && !items.any((item) => _board.range.contains(board.zone.wallOf(item.start).day));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AppBoard<BookableSession>(
            key: const ValueKey('appointment-desk-board'),
            controller: _board,
            // without the hours of the practitioners the board would call a day off free
            read: lost ? AsyncError<Object?>(times.error!, times.stackTrace!) : read,
            items: worked == null ? null : items,
            onRetry: () => ref
              ..invalidate(practitionerTimesProvider(workspaceId))
              ..invalidate(appointmentSessionsProvider(key)),
            zone: board.zone,
            compact: board.compact,
            // a free time leads to the booking of a client whatever the calendar allows by hand
            options: board.options.copyWith(creates: true),
            hours: worked == null || worked.isEmpty ? board.hours : OpenHours.ofAny(worked.values),
            resourceHours: worked ?? const {},
            resources: [
              for (final MapEntry(:key, :value) in practitioners.entries) BoardResource(id: key, title: value),
            ],
            editing: _editing,
            onOpen: (item) => _panel(opened: item.data),
            onNew: _book,
            forms: BoardForm.values,
            filters: none
                ? Padding(
                    padding: AppSpacing.lgH,
                    child: Text(l10n.appointmentDeskEmpty, key: const ValueKey('appointment-desk-empty')),
                  )
                : null,
            tools: [
              BoardTool(
                toolKey: 'new',
                icon: Icons.person_add_alt_1_outlined,
                label: l10n.appointmentForClientAction,
                onPressed: _book,
                place: BoardToolPlace.primary,
              ),
              if (features.contains(WorkspaceFeature.calendarFileExport))
                BoardTool(
                  toolKey: 'calendar-file',
                  icon: Icons.download_outlined,
                  label: l10n.meCalendarDownload,
                  onPressed: items == null || none ? null : () => unawaited(_save(items)),
                ),
            ],
          ),
        ),
        ?_beside(context, practitioners),
      ],
    );
  }

  /// When each of [practitioners] works by [times] while the business is open, so that lunch, a day off and a closed day
  /// are not called free; whoever has no hours is never free. Null until the hours are read.
  Map<String, OpenHours>? _worked(List<PractitionerTimes>? times, Iterable<String> practitioners) {
    if (times == null) return null;
    final OpenHours(:byWeekday, :closures) = widget.board.hours;
    final worked = teacherHours(times, closures: closures, openOn: byWeekday.keys);
    return {for (final id in practitioners) id: worked[id] ?? OpenHours(const {}, closures: closures)};
  }

  BoardItem<BookableSession> _itemOf(BookableSession session, Map<String, String> practitioners) {
    final room = session.roomName.isEmpty ? context.l10n.sessionPlannerOnline : session.roomName;
    final asRow = _board.form == BoardForm.resources;
    return BoardItem(
      id: session.id,
      title: session.serviceName,
      detail: [if (!asRow) practitioners[session.practitionerId]!, room].join(' · '),
      placement: Placement(start: session.startsAt, end: session.endsAt, resourceId: session.practitionerId),
      data: session,
      tone: switch (widget.board.colour) {
        CalendarColour.what => session.serviceId,
        CalendarColour.who => session.practitionerId,
        CalendarColour.where => room,
      },
      acts: _mayReassign(session) ? const {ItemAct.reassign} : const {},
    );
  }

  /// An appointment still to come, by whoever books for any practitioner.
  bool _mayReassign(BookableSession session) =>
      mayReassignAppointments(ref.watch(myPermissionsProvider)) &&
      session.startsAt.isAfter(ref.watch(clockProvider).now());

  /// Only a practitioner who gives the service is given the appointment.
  Verdict _givesService(BoardChange<BookableSession> change, BoardFacts<BookableSession> facts) {
    final session = change.item?.data, to = change.after?.resourceId;
    if (session == null || !change.changesResource || _candidate(session, to) != null) return const Fits();
    final words = context.l10n.appointmentReassignNotDelivered(_practitioners[to] ?? '', session.serviceName);
    return Blocks(BoardIssue.other, words);
  }

  AppointmentPractitioner? _candidate(BookableSession session, String? id) =>
      reassignCandidates(session, widget.services).where((practitioner) => practitioner.id == id).firstOrNull;

  /// A free time opens the panel, which books; an appointment put into another row goes to its practitioner.
  Future<ChangeResult<BookableSession>> _apply(BoardChange<BookableSession> change) async {
    final after = change.after!, session = change.item?.data, zone = widget.board.zone;
    if (session == null) {
      _book(day: zone.wallOf(after.start).day.date, practitionerId: after.resourceId, at: after.start);
      return const Declined();
    }
    final to = _candidate(session, after.resourceId), l10n = context.l10n, format = businessClockFormatOf(context);
    if (to == null || !await confirmBoardMove(context, ref, change, zone: zone, mine: false, to: to.name)) {
      return const Declined();
    }
    final refused = await ref.read(appointmentReassignCommandsProvider).send(widget.workspaceId, (
      sessionId: session.id,
      practitionerId: to.id,
      roomId: null,
    ));
    if (refused != null) return Refused(words: reassignRefusalText(l10n, format, refused, session, to.name));
    if (mounted) ref.invalidate(appointmentSessionsProvider);
    return Applied(undo: change.inverse);
  }

  /// The panel, or what the page puts in its place.
  Widget? _beside(BuildContext context, Map<String, String> practitioners) {
    final l10n = context.l10n, workspaceId = widget.workspaceId, services = widget.services;
    return switch ((_booking, _opened)) {
      (final start?, _) => AppointmentDeskPanel(
        title: l10n.appointmentForClientAction,
        onClose: _close,
        child: AppointmentDeskBooking(
          key: ValueKey('appointment-desk-booking-$_opening'),
          workspaceId: workspaceId,
          services: [
            ?_first,
            for (final service in services)
              if (service.id != _first?.id) service,
          ],
          start: start,
        ),
      ),
      (_, final session?) => AppointmentDeskPanel(
        title: l10n.lexiconWordAppointment,
        onClose: _close,
        child: AppointmentDeskDetail(
          session: session,
          practitioner: practitioners[session.practitionerId] ?? '',
          rosterShown: ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewRoster),
          onReassign: _mayReassign(session) ? () => unawaited(_reassign(session)) : null,
        ),
      ),
      _ => widget.aside?.call(context, (service) => _book(first: service)),
    };
  }

  /// Hands [session] to another practitioner in a form; once it is done the panel closes, the board drawing it anew.
  Future<void> _reassign(BookableSession session) async {
    final done = await AppointmentReassignSheet.open(
      context,
      ref,
      workspaceId: widget.workspaceId,
      session: session,
      services: widget.services,
    );
    if (done && mounted) _close();
  }

  Future<void> _save(List<BoardItem<BookableSession>> items) => saveBoardFile(
    context,
    ref,
    events: eventsOf(
      items,
      days: _board.range,
      zone: widget.board.zone,
      uid: (item) => classUid(widget.workspaceId, item.data.id),
      place: (item) => item.data.roomName,
    ),
    from: _board.range.first,
    name: ref.read(currentWorkspaceProvider).value?.name ?? '',
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's dates in a business: what they booked, what waits, what is due; and a member's, for who may look at them. A
// booking of one's own is carried to another time here, within what its own page offers; everything else opens where it
// belongs.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/calendar/calendar_kind_labels.dart';
import '../../core/calendar/calendar_uid.dart';
import '../../core/help/help_hint.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/observe/task_observer.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/kept_unless_refused.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/board/app_board.dart';
import '../../core/ui/board/board_file.dart';
import '../../core/ui/board/board_filters.dart';
import '../../core/ui/board/board_tools.dart';
import '../../features/calendar/domain/calendar_observation.dart';
import '../../features/calendar/domain/calendar_tasks.dart';
import '../../features/calendar/presentation/screens/calendar_hub/calendar_hub_projects.dart';
import '../../features/calendar/presentation/screens/calendar_hub/calendar_hub_rules.dart';
import '../../features/calendar/presentation/screens/calendar_hub/calendar_item_open.dart';
import '../../features/calendar/providers/calendar_providers.dart';
import '../../features/events/presentation/widgets/calendar_decisions.dart';
import '../../features/events/providers/waiting_bookings.dart' show waitingBookingIdsProvider;
import '../../features/plan/providers/floor_plan_providers.dart' show targetNamesProvider;
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/domain/reservation_calendar_file.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/sessions/domain/class_calendar_file.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/providers/recorded_note_words.dart' show notePlainTextShownProvider;
import '../../features/workspace/providers/workspace_providers.dart';
import '../projects_calendar.dart';
import 'booking_moves.dart';
import 'my_calendar_entries.dart';
import 'my_calendar_filters.dart';

class MyCalendar extends ConsumerStatefulWidget {
  const MyCalendar({
    required this.controller,
    required this.board,
    required this.filter,
    required this.onFilter,
    required this.onAlerts,
    super.key,
  });

  final BoardController controller;
  final BusinessBoard board;
  final MyCalendarFilter filter;
  final ValueChanged<MyCalendarFilter> onFilter;

  /// Shows the alerts; null where the calendar has none of its own, and the decisions stand here instead.
  final VoidCallback? onAlerts;

  @override
  ConsumerState<MyCalendar> createState() => _MyCalendarState();
}

class _MyCalendarState extends ConsumerState<MyCalendar> with CalendarItemOpening {
  late final _editing = BoardEditing<MyEntry>(apply: _apply, rules: [withinRights, _judge]);

  BoardController get _board => widget.controller;

  @override
  void dispose() {
    _editing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, zone = widget.board.zone, days = _board.weeks;
    keepBookingRules(ref);
    final features = ref.watch(enabledFeaturesSyncProvider), permissions = ref.watch(myPermissionsProvider);
    final me = ref.watch(myMemberProvider).value?.id;
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const <String, String>{}; // empty-ok: a name not read is left out
    // looking at another member's dates is a permission; the server asks again for every kind
    final others =
        permissions.contains(WorkspacePermission.viewFinances) ||
        permissions.contains(WorkspacePermission.manageMembers);
    final filters = MyCalendarFilters(
      l10n,
      offered: _offered(features),
      members: others ? ({...names}..remove(me)) : const {},
      names: names,
    );
    final kinds = _kindsOf(features), memberId = widget.filter.memberId;
    final query = CalendarQuery(
      from: zone.instantOf(days.first, 0).toUtc(),
      to: zone.instantOf(days.last + 1, 0).toUtc(),
      kinds: askedCalendarKinds(kinds, validations: features.contains(WorkspaceFeature.calendarValidations)),
      memberId: memberId,
    );
    final projects = hubProjects(ref, projectsOnCalendar, query, kinds: kinds, memberId: memberId);
    final page = keptUnlessRefused(ref.watch(calendarItemsProvider(query))), format = ref.watch(appFormatProvider);
    final items = switch (page.value) {
      null => null,
      final known => MyCalendarEntries(
        l10n: l10n,
        format: format,
        zone: zone,
        now: ref.watch(clockProvider).now(),
        subject: known.subjectMemberId,
        isMine: memberId == null || memberId == me,
        names: names,
        places: ref.watch(targetNamesProvider).value ?? const {}, // empty-ok: the row says what the place was called
        bookings: _bookings(days, features),
        waiting: ref.watch(waitingBookingIdsProvider),
        noteText: ref.watch(notePlainTextShownProvider),
        actsOf: (booking) => bookingActs(ref, booking, amongHours: _amongHours),
      ).of([...known.items, ...projects.items]),
    };
    final mayBook =
        features.contains(WorkspaceFeature.placeBooking) && permissions.contains(WorkspacePermission.makeReservations);
    void book() => context.go(Uri(path: '/reserve', queryParameters: {'day': _board.anchor.iso}).toString());
    return AppBoard<MyEntry>(
      key: const ValueKey('my-calendar'),
      controller: _board,
      read: page,
      items: items,
      onRetry: () => ref.invalidate(calendarItemsProvider),
      zone: zone,
      compact: widget.board.compact,
      options: widget.board.options.copyWith(creates: false),
      hours: widget.board.hours,
      editing: _editing,
      onOpen: (entry) => unawaited(_open(entry.data.item)),
      onNew: mayBook ? book : null,
      sign: _signOf,
      forms: _forms(features),
      tip: const HelpHint(HelpHintId.calendar),
      filters: _underTools(filters, projects.error, page.value?.locked ?? const {}),
      tools: [
        if (mayBook)
          BoardTool(
            toolKey: 'new',
            icon: Icons.add,
            label: l10n.calendarDeskNew,
            onPressed: book,
            place: BoardToolPlace.primary,
          ),
        BoardTool(
          toolKey: 'filters',
          icon: Icons.filter_list,
          label: l10n.calendarFilters,
          onPressed: () =>
              unawaited(openBoardFilters(context, filter: widget.filter, fields: filters.fields, onChanged: _narrow)),
          place: BoardToolPlace.beside,
        ),
        if (features.contains(WorkspaceFeature.calendarFileExport))
          BoardTool(
            toolKey: 'calendar-file',
            icon: Icons.download_outlined,
            label: l10n.meCalendarDownload,
            onPressed: items == null ? null : () => unawaited(_save(items)),
          ),
      ],
    );
  }

  /// Without the calendar's views the dates are a list, as the business asked.
  static List<BoardForm> _forms(Set<WorkspaceFeature> features) => features.contains(WorkspaceFeature.calendarViews)
      ? const [BoardForm.times, BoardForm.list]
      : const [BoardForm.list];

  /// The kinds this business has; the bookings alone where it does not want everything dated in one calendar.
  List<CalendarKind> _offered(Set<WorkspaceFeature> features) {
    if (!features.contains(WorkspaceFeature.calendarHub)) return const [CalendarKind.reservation];
    final validations = features.contains(WorkspaceFeature.calendarValidations);
    final sessions = features.contains(WorkspaceFeature.sessions), projects = projectsOnCalendar.offered(ref);
    return [
      for (final kind in calendarChipOrder)
        if (calendarKindOffered(kind, validations: validations, sessions: sessions, projects: projects)) kind,
    ];
  }

  Set<CalendarKind>? _kindsOf(Set<WorkspaceFeature> features) =>
      features.contains(WorkspaceFeature.calendarHub) ? widget.filter.kinds : const {CalendarKind.reservation};

  /// The bookings of the months in sight, by id: what a hand can change.
  Map<String, Reservation> _bookings(DayRange days, Set<WorkspaceFeature> features) => {
    if (features.contains(WorkspaceFeature.placeBooking))
      for (final month in {for (final day in days.days) day.iso.substring(0, 7)})
        for (final booking in _bookingsOf(month)) booking.id: booking,
  };

  List<Reservation> _bookingsOf(String month) =>
      ref.watch(reservationsForMonthProvider(month)).value ?? const []; // empty-ok: it only stays where it is

  bool get _amongHours => _board.form == BoardForm.times && _board.period != BoardPeriod.month;

  static IconData? _signOf(BoardItem<MyEntry> entry) => switch (entry.data.item.bookingState) {
    CalendarBookingState.checkedIn ||
    CalendarBookingState.completed when entry.data.item.kind == CalendarKind.reservation => Icons.check,
    _ => null,
  };

  Widget _underTools(MyCalendarFilters filters, Object? projectsError, Set<CalendarKind> locked) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onAlerts == null) const CalendarDecisions(),
        if (projectsError != null)
          ReadFailureBanner(error: projectsError, onRetry: () => projectsOnCalendar.retry(ref)),
        BoardFilterLine(inUse: filters.inUse(widget.filter), onChanged: _narrow),
        if (locked.isNotEmpty)
          Padding(
            padding: AppSpacing.smH,
            child: Text(
              context.l10n.calendarLockedKinds(
                [for (final kind in locked) calendarKindLabel(context.l10n, kind)].join(', '),
              ),
              key: const ValueKey('calendar-locked'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }

  void _narrow(MyCalendarFilter next) {
    final before = widget.filter;
    if (calendarKindChange(before.kinds, next.kinds) case final change?) {
      taskObserver.step(CalendarActions.filterKind, target: change.target, payload: {'switch_to': change.switchTo});
    }
    if (next.memberId != before.memberId) {
      taskObserver.step(
        CalendarActions.chooseWhose,
        payload: {'calendar_of': next.memberId == null ? 'mine' : 'someone_else'},
      );
    }
    widget.onFilter(next);
  }

  Verdict _judge(BoardChange<MyEntry> change, BoardFacts<MyEntry> facts) =>
      judgeBooking(ref, context.l10n, change, facts);

  Future<ChangeResult<MyEntry>> _apply(BoardChange<MyEntry> change) async {
    final booking = change.item?.data.booking;
    if (booking == null) return const Declined();
    final result = await moveBooking(context, ref, change, booking, zone: widget.board.zone);
    if (mounted && result is Applied) ref.invalidate(calendarItemsProvider);
    return result;
  }

  Future<void> _open(CalendarItem item) async {
    if (calendarOpenedKind(item) case final opened?) {
      taskObserver.step(CalendarActions.openItem, payload: {'item_kind': opened});
    }
    await openCalendarItem(
      item,
      showAlerts: widget.onAlerts ?? () {},
      country: () => ref.read(currentWorkspaceProvider).value?.countryCode ?? '',
    );
  }

  /// The dates on screen as a calendar file. A booking and a class keep the name they have in their own files, so whoever
  /// imported one before finds it again and not beside it.
  Future<void> _save(List<BoardItem<MyEntry>> entries) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    final installation = await ref.read(installationProvider.future);
    if (!mounted || workspace == null) return;
    final events = eventsOf(
      entries,
      days: _board.range,
      zone: widget.board.zone,
      uid: (entry) {
        final item = entry.data.item;
        return switch (item.kind) {
          CalendarKind.reservation => reservationUid(installation, item.id),
          CalendarKind.session => classUid(workspace.id, item.id),
          _ => calendarUid('deskilo-calendar␟${item.kind.wire}␟${item.id}'),
        };
      },
      place: (_) => workspace.name,
    );
    await saveBoardFile(context, ref, events: events, from: _board.range.first, name: workspace.name);
  }
}
